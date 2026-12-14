'use strict';

const AI_BASE = 'http://127.0.0.1:8000';

const SAMPLE_SLUGS = new Set([
    'hongloumeng',
    'xiyouji'
]);

const importing = new Set();

function fail(status, message) {
    const error = new Error(message);
    error.status = status;
    return error;
}

async function requestAI(path, options = {}) {

    const response = await fetch(AI_BASE + path, {
        ...options,
        signal: AbortSignal.timeout(600000)
    });

    const text = await response.text();

    let data;

    try {
        data = JSON.parse(text);
    } catch {
        throw fail(502, 'AI Reader 返回无效数据');
    }

    if (!response.ok) {
        const detail = typeof data.detail === 'string'
            ? data.detail
            : JSON.stringify(data.detail || data);

        throw fail(response.status, detail);
    }

    return data;
}

function postJSON(path, body) {
    return requestAI(path, {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json; charset=utf-8'
        },
        body: JSON.stringify(body)
    });
}

function initMapping(db) {

    db.exec(`
        CREATE TABLE IF NOT EXISTS ai_novel_mapping (
            novel_id INTEGER PRIMARY KEY,
            ai_novel_id TEXT NOT NULL,
            total_chapters INTEGER NOT NULL,
            file_hash TEXT,
            task_id TEXT,
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
    `);
}

function getLocalNovel(db, novelId) {

    if (!Number.isSafeInteger(novelId) || novelId <= 0) {
        throw fail(400, '无效的小说ID');
    }

    const novel = db.prepare(`
        SELECT id, slug, title, author
        FROM novels
        WHERE id = ?
    `).get(novelId);

    if (!novel) {
        throw fail(404, '小说不存在');
    }

    return novel;
}

function getMapping(db, novelId) {

    return db.prepare(`
        SELECT *
        FROM ai_novel_mapping
        WHERE novel_id = ?
    `).get(novelId);
}

function getLocalChapters(db, novelId) {

    return db.prepare(`
        SELECT chapter_no, title, content
        FROM chapters
        WHERE novel_id = ?
        ORDER BY chapter_no
    `).all(novelId);
}

async function findSample(novel) {

    if (!SAMPLE_SLUGS.has(novel.slug)) {
        return null;
    }

    const result = await requestAI('/api/novels');

    const matches = result.novels.filter(
        item => item.is_sample &&
                item.title === novel.title
    );

    if (matches.length !== 1) {
        return null;
    }

    return matches[0];
}

function normalizeTitle(title) {

    return String(title || '')
        .normalize('NFKC')
        .trim()
        .replace(
            /^第[0-9零〇一二两三四五六七八九十百千万]+[回章节卷部]\s*/,
            ''
        )
        .replace(/[^\p{L}\p{N}]/gu, '');
}

function exportNovel(chapters) {

    if (chapters.length === 0) {
        throw fail(400, '小说没有正文');
    }

    const parts = chapters.map((chapter, index) => {

        const title = String(chapter.title || '')
            .replace(/[\r\n]+/g, ' ')
            .trim();

        let content = String(chapter.content || '')
            .replace(/^\uFEFF/, '')
            .trim();

        if (!content) {
            throw fail(400, `第${index + 1}章正文为空`);
        }

        // Avoid repeating titles already in chapter content.
        const lines = content.split(/\r?\n/);

        if (
            normalizeTitle(title) &&
            normalizeTitle(lines[0]) === normalizeTitle(title)
        ) {
            lines.shift();
            content = lines.join('\n').trim();
        }

        const cleanTitle = title.replace(
            /^第[0-9零〇一二两三四五六七八九十百千万]+[回章节卷部]\s*/,
            ''
        );

        // Use a consistent chapter heading format.
        const heading =
            `第${index + 1}回 ${cleanTitle || title}`;

        return {
            title: heading,
            text: heading + '\n' + content
        };
    });

    return {
        text: parts.map(p => p.text).join('\n\n'),
        titles: parts.map(p => p.title)
    };
}

async function uploadNovel(novel, chapters) {

    const exported = exportNovel(chapters);

    const form = new FormData();

    form.append(
        'file',
        new Blob([exported.text], {
            type: 'text/plain;charset=utf-8'
        }),
        `novel-${novel.id}.txt`
    );

    const preview = await requestAI(
        '/api/novels/upload',
        {
            method: 'POST',
            body: form
        }
    );

    if (preview.total_chapters !== chapters.length) {
        throw fail(
            422,
            `章节切分不一致：阅读器${chapters.length}章，` +
            `AI Reader ${preview.total_chapters}章`
        );
    }

    // Validate every chapter title before confirming.
    if (!Array.isArray(preview.chapters) ||
        preview.chapters.length !== chapters.length) {
        throw fail(422, '章节预览不完整');
    }

    for (let i = 0; i < chapters.length; i++) {

        const actual = preview.chapters[i];

        if (actual.chapter_num !== i + 1 ||
            normalizeTitle(actual.title) !==
            normalizeTitle(exported.titles[i])) {

            throw fail(
                422,
                `第${i + 1}章标题或编号不匹配`
            );
        }
    }

    return preview;
}

async function inspectRemote(aiNovelId, expectedTotal) {

    const remote = await requestAI(
        `/api/novels/${aiNovelId}`
    );

    const result = await requestAI(
        `/api/novels/${aiNovelId}/chapters`
    );

    const chapters = result.chapters;

    if (!Array.isArray(chapters) ||
        remote.total_chapters !== expectedTotal ||
        chapters.length !== expectedTotal) {
        throw fail(409, 'AI知识库章节数与导入记录不一致');
    }

    const completed = chapters.filter(
        c => c.analysis_status === 'completed'
    ).length;

    const failed = chapters.filter(
        c => c.analysis_status === 'failed'
    ).length;

    const latest = await requestAI(
        `/api/novels/${aiNovelId}/analysis/latest`
    );

    const task = latest.task || null;

    let status = 'pending';

    if (task && ['running', 'paused'].includes(task.status)) {
        status = task.status;
    } else if (completed === expectedTotal) {
        status = 'ready';
    } else if (task) {
        status = task.status === 'completed'
            ? 'incomplete'
            : task.status;
    }

    return {
        remote,
        task,
        status,
        completed,
        failed,
        total: expectedTotal,
        progress: completed / expectedTotal
    };
}

async function getStatus(db, novelId) {

    const novel = getLocalNovel(db, novelId);
    const mapping = getMapping(db, novelId);

    if (!mapping) {

        const sample = await findSample(novel);

        if (sample) {
            const total = sample.total_chapters;
            const progress = sample.analysis_progress || 0;

            return {
                novelId,
                novelTitle: novel.title,
                aiNovelId: sample.id,
                status: progress >= 1 ? 'ready' : 'pending',
                totalChapters: total,
                completedChapters: Math.round(total * progress),
                progress,
                isSample: true
            };
        }

        return {
            novelId,
            novelTitle: novel.title,
            status: importing.has(novelId)
                ? 'importing'
                : 'not_imported',
            totalChapters: getLocalChapters(db, novelId).length,
            completedChapters: 0,
            progress: 0
        };
    }

    const info = await inspectRemote(
        mapping.ai_novel_id,
        mapping.total_chapters
    );

    return {
        novelId,
        novelTitle: novel.title,
        aiNovelId: mapping.ai_novel_id,
        taskId: info.task?.id || mapping.task_id,
        status: importing.has(novelId)
            && info.status === 'pending'
            ? 'importing'
            : info.status,
        totalChapters: info.total,
        completedChapters: info.completed,
        failedChapters: info.failed,
        currentChapter: info.task?.current_chapter || 0,
        progress: info.progress,
        isSample: false
    };
}

async function resolveMappedNovel(db, novelId) {

    const mapping = getMapping(db, novelId);

    // No mapping: preserve the original sample-book logic.
    if (!mapping) {
        return null;
    }

    getLocalNovel(db, novelId);

    const localTotal = db.prepare(`
        SELECT COUNT(*) AS total
        FROM chapters
        WHERE novel_id = ?
    `).get(novelId).total;

    if (localTotal !== mapping.total_chapters) {
        throw fail(409, '本地小说章节已变化，需要更新知识库');
    }

    const info = await inspectRemote(
        mapping.ai_novel_id,
        mapping.total_chapters
    );

    if (info.status !== 'ready') {
        throw fail(409, '该小说知识库尚未构建完成');
    }

    return {
        ...info.remote,
        analysis_progress: 1
    };
}

async function importAndAnalyze(db, novelId, options) {

    const novel = getLocalNovel(db, novelId);

    let mapping = getMapping(db, novelId);

    if (!mapping) {

        const sample = await findSample(novel);

        if (sample) {
            return getStatus(db, novelId);
        }
    }

    if (importing.size > 0) {
        throw fail(409, '已有小说导入请求正在处理');
    }

    importing.add(novelId);

    try {

        const chapters = getLocalChapters(db, novelId);

        if (options.previewOnly === true) {

            const preview = await uploadNovel(novel, chapters);

            return {
                novelId,
                status: 'preview',
                localChapters: chapters.length,
                aiChapters: preview.total_chapters,
                totalWords: preview.total_words,
                duplicateNovelId: preview.duplicate_novel_id,
                diagnosis: preview.diagnosis,
                warnings: preview.warnings
            };
        }

        if (!mapping) {

            // 1. Upload and validate chapter splitting.
            const preview = await uploadNovel(novel, chapters);

            let remote;

            // 2. Reuse an existing identical upload if present.
            if (preview.duplicate_novel_id) {

                remote = await requestAI(
                    `/api/novels/${preview.duplicate_novel_id}`
                );

                const existing = await requestAI(
                    `/api/novels/${remote.id}/chapters`
                );

                if (existing.chapters.some(c => c.is_excluded)) {
                    throw fail(409, '重复知识库存在被排除章节');
                }

            } else {

                // 3. Confirm through the original API.
                remote = await postJSON('/api/novels/confirm', {
                    file_hash: preview.file_hash,
                    title: novel.title,
                    author: novel.author || null,
                    excluded_chapters: []
                });
            }

            if (remote.total_chapters !== chapters.length) {
                throw fail(409, '导入后的章节数量不一致');
            }

            // 4. Persist mapping before starting expensive analysis.
            db.prepare(`
                INSERT INTO ai_novel_mapping
                    (novel_id, ai_novel_id,
                     total_chapters, file_hash)
                VALUES (?, ?, ?, ?)
            `).run(
                novelId,
                remote.id,
                remote.total_chapters,
                preview.file_hash
            );

            mapping = getMapping(db, novelId);
        }

        if (mapping.total_chapters !== chapters.length) {
            throw fail(409, '本地小说章节已变化');
        }

        const info = await inspectRemote(
            mapping.ai_novel_id,
            mapping.total_chapters
        );

        if (
            info.status === 'ready' ||
            info.status === 'running' ||
            info.status === 'paused' ||
            options.startAnalysis === false
        ) {
            return getStatus(db, novelId);
        }

        // 5. Let AI Reader handle the original analysis task.
        const task = await postJSON(
            `/api/novels/${mapping.ai_novel_id}/analyze`,
            {
                chapter_start: 1,
                chapter_end: mapping.total_chapters,
                force: false
            }
        );

        db.prepare(`
            UPDATE ai_novel_mapping
            SET task_id = ?
            WHERE novel_id = ?
        `).run(task.task_id, novelId);

        return getStatus(db, novelId);

    } finally {
        importing.delete(novelId);
    }
}

function registerImportRoutes(app, db, requireAuth) {

    initMapping(db);

    require('./novel_import').registerNovelImportRoutes(
        app,
        db,
        requireAuth,
        {
            requestAI,
            postJSON,
            importAndAnalyze
        }
    );

    app.get(
        '/api/ai/status/:novelId',
        requireAuth,
        async (req, res) => {
            try {

                const result = await getStatus(
                    db, Number(req.params.novelId)
                );

                res.json(result);

            } catch (error) {

                res.status(error.status || 503).json({
                    error: error.message
                });
            }
        }
    );

    app.post(
        '/api/ai/import/:novelId',
        requireAuth,
        async (req, res) => {
            try {

                const result = await importAndAnalyze(
                    db,
                    Number(req.params.novelId),
                    req.body || {}
                );

                res.status(
                    result.status === 'running' ? 202 : 200
                ).json(result);

            } catch (error) {

                console.error('[AI Import]', error.message);

                res.status(error.status || 503).json({
                    error: error.message
                });
            }
        }
    );
}

module.exports = {
    registerImportRoutes,
    resolveMappedNovel
};