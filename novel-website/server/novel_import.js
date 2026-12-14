'use strict';

const express = require('express');
const { randomUUID } = require('node:crypto');

let busy = false;

function fail(status, message) {
    const error = new Error(message);
    error.status = status;
    return error;
}

function registerNovelImportRoutes(
    app,
    db,
    requireAuth,
    services
) {
    const {
        requestAI,
        postJSON,
        importAndAnalyze
    } = services;

    app.post(
        '/api/novels/import-txt',

        requireAuth,

        express.raw({
            type: 'application/octet-stream',
            limit: '10mb'
        }),

        async (req, res) => {

            if (busy) {
                return res.status(409).json({
                    error: '已有小说正在导入，请稍后再试'
                });
            }

            busy = true;

            try {

                // 1. Validate uploaded file.

                if (!Buffer.isBuffer(req.body) ||
                    req.body.length === 0) {
                    throw fail(400, '小说文件为空或格式无效');
                }

                const title = String(
                    req.query.title || ''
                ).trim();

                const author = String(
                    req.query.author || ''
                ).trim();

                const startAnalysis =
                    req.query.startAnalysis !== 'false';

                if (title.length > 100 ||
                    author.length > 100) {
                    throw fail(400, '书名或作者名称过长');
                }

                // 2. Use the original AI Reader TXT parser.

                const form = new FormData();

                form.append(
                    'file',
                    new Blob([req.body], {
                        type: 'text/plain'
                    }),
                    'uploaded.txt'
                );

                const preview = await requestAI(
                    '/api/novels/upload',
                    {
                        method: 'POST',
                        body: form
                    }
                );

                if (!preview.file_hash) {
                    throw fail(422, '小说解析失败');
                }

                let remote;

                // 3. Reuse previously imported identical files.

                if (preview.duplicate_novel_id) {

                    remote = await requestAI(
                        `/api/novels/${preview.duplicate_novel_id}`
                    );

                } else {

                    if (!Number.isSafeInteger(
                        preview.total_chapters
                    ) || preview.total_chapters <= 0) {
                        throw fail(422, '未识别到有效章节');
                    }

                    if (preview.total_chapters > 5000) {
                        throw fail(422, '章节数量超过导入限制');
                    }

                    remote = await postJSON(
                        '/api/novels/confirm',
                        {
                            file_hash: preview.file_hash,
                            title: title ||
                                preview.title ||
                                '未命名小说',
                            author: author ||
                                preview.author ||
                                '未知',
                            excluded_chapters: []
                        }
                    );
                }

                if (!remote.id) {
                    throw fail(502, 'AI Reader 未返回小说ID');
                }

                // 4. Prevent duplicate local books.

                const existing = db.prepare(`
                    SELECT n.id, n.title
                    FROM ai_novel_mapping m
                    JOIN novels n ON n.id = m.novel_id
                    WHERE m.ai_novel_id = ?
                    LIMIT 1
                `).get(remote.id);

                if (existing) {

                    // Reimporting an identical TXT restores
                    // the original local novel and AI mapping.
                    db.prepare(`
                        DELETE FROM deleted_novels
                        WHERE novel_id = ?
                    `).run(existing.id);

                    res.json({
                        novelId: existing.id,
                        novelTitle: existing.title,
                        aiNovelId: remote.id,
                        duplicate: true
                    });

                    if (startAnalysis) {
                        setImmediate(() => {
                            importAndAnalyze(
                                db, existing.id, {}
                            ).catch(error => {
                                console.error(
                                    '[AI Start]',
                                    error.message
                                );
                            });
                        });
                    }

                    return;
                }

                // 5. Retrieve the parsed chapter directory.

                const directory = await requestAI(
                    `/api/novels/${remote.id}/chapters`
                );

                if (!Array.isArray(directory.chapters) ||
                    directory.chapters.length === 0 ||
                    directory.chapters.length !==
                        remote.total_chapters) {

                    throw fail(422, '小说目录不完整');
                }

                const chapters = [...directory.chapters]
                    .sort(
                        (a, b) =>
                            a.chapter_num - b.chapter_num
                    );

                if (chapters.length > 5000) {
                    throw fail(422, '章节数量超过导入限制');
                }

                // 6. Read the actual text stored by AI Reader.
                // Use small batches to avoid excessive requests.

                const records = [];

                for (let i = 0; i < chapters.length; i += 4) {

                    const batch = chapters.slice(i, i + 4);

                    const items = await Promise.all(
                        batch.map(async chapter => {

                            const detail = await requestAI(
                                `/api/novels/${remote.id}/chapters/${chapter.chapter_num}`
                            );

                            if (
                                typeof detail.content !==
                                    'string' ||
                                !detail.content.trim()
                            ) {
                                throw fail(
                                    422,
                                    `第${chapter.chapter_num}章正文为空`
                                );
                            }

                            return {
                                chapterNo: chapter.chapter_num,
                                title: detail.title ||
                                    chapter.title ||
                                    `第${chapter.chapter_num}章`,
                                content: detail.content
                            };
                        })
                    );

                    records.push(...items);
                }

                // Ensure chapter numbers are continuous.

                for (let i = 0; i < records.length; i++) {
                    if (records[i].chapterNo !== i + 1) {
                        throw fail(422, '章节编号不连续');
                    }
                }

                // 7. Save the local novel, chapters and mapping
                // in one SQLite transaction.

                const novelTitle =
                    title || remote.title || '未命名小说';

                const novelAuthor =
                    author || remote.author || '未知';

                const wordCount =
                    Number.isSafeInteger(remote.total_words)
                    ? remote.total_words
                    : records.reduce(
                        (sum, c) =>
                            sum + Array.from(c.content).length,
                        0
                    );

                const saveNovel = db.transaction(() => {

                    const result = db.prepare(`
                        INSERT INTO novels (
                            slug,
                            title,
                            author,
                            category,
                            word_count,
                            description,
                            cover_start,
                            cover_end
                        )
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    `).run(
                        'imported-' + randomUUID(),
                        novelTitle,
                        novelAuthor,
                        '导入小说',
                        wordCount,
                        `用户导入的小说，共${records.length}章。`,
                        '#648B78',
                        '#345B49'
                    );

                    const novelId = Number(
                        result.lastInsertRowid
                    );

                    const insertChapter = db.prepare(`
                        INSERT INTO chapters (
                            novel_id,
                            chapter_no,
                            title,
                            content
                        )
                        VALUES (?, ?, ?, ?)
                    `);

                    for (const chapter of records) {

                        insertChapter.run(
                            novelId,
                            chapter.chapterNo,
                            chapter.title,
                            chapter.content
                        );
                    }

                    db.prepare(`
                        INSERT INTO ai_novel_mapping (
                            novel_id,
                            ai_novel_id,
                            total_chapters,
                            file_hash
                        )
                        VALUES (?, ?, ?, ?)
                    `).run(
                        novelId,
                        remote.id,
                        records.length,
                        preview.file_hash
                    );

                    return novelId;
                });

                const novelId = saveNovel();

                const completed = chapters.filter(
                    c => c.analysis_status === 'completed'
                ).length;

                const ready =
                    completed === records.length;

                console.log(
                    '[Novel Import]',
                    novelTitle,
                    'localId:', novelId,
                    'aiId:', remote.id,
                    'chapters:', records.length
                );

                // 8. Return immediately after local import.

                res.status(201).json({
                    novelId,
                    novelTitle,
                    author: novelAuthor,
                    aiNovelId: remote.id,
                    totalChapters: records.length,
                    completedChapters: completed,
                    wordCount,
                    status: ready ? 'ready' : 'pending',
                    autoAnalysis: startAnalysis,
                    duplicate: false
                });

                // 9. Start analysis independently of the
                // completed HTTP response.

                if (startAnalysis && !ready) {

                    setImmediate(() => {

                        importAndAnalyze(
                            db,
                            novelId,
                            {}
                        ).then(result => {

                            console.log(
                                '[AI Auto Analysis]',
                                novelId,
                                result.status
                            );

                        }).catch(error => {

                            console.error(
                                '[AI Auto Analysis Failed]',
                                novelId,
                                error.message
                            );
                        });
                    });
                }

            } catch (error) {

                console.error(
                    '[Novel Import Failed]',
                    error.message
                );

                if (!res.headersSent) {
                    res.status(error.status || 503).json({
                        error: error.message
                    });
                }

            } finally {
                busy = false;
            }
        }
    );
}

module.exports = {
    registerNovelImportRoutes
};