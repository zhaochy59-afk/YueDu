'use strict';

const { randomUUID } = require('node:crypto');

const AI_BASE = process.env.AI_READER_URL
    || 'http://127.0.0.1:8000';

const SUPPORTED_BOOKS = {
    hongloumeng: '红楼梦',
    xiyouji: '西游记'
};

// 只保存会话归属及连接状态。
// 对话历史由原版 AI Reader 管理。
const conversations = new Map();

function fail(status, message) {
    return Object.assign(new Error(message), { status });
}

// 调用 AI Reader 原有 REST 接口
async function requestAI(path, options = {}) {
    const response = await fetch(AI_BASE + path, {
        ...options,
        headers: {
            'Content-Type': 'application/json'
        },
        signal: AbortSignal.timeout(10000)
    });

    if (!response.ok) {
        throw fail(502, `AI Reader HTTP ${response.status}`);
    }

    return response.json();
}

// 将本地整数小说 ID 映射为 AI Reader UUID
async function resolveNovel(db, novelId) {

    const importedNovel =
        await require('./ai_import').resolveMappedNovel(
            db, novelId
        );

    if (importedNovel) {
        return importedNovel;
    }

    const book = db.prepare(
        'SELECT id, slug, title FROM novels WHERE id = ?'
    ).get(novelId);

    if (!book) {
        throw fail(404, '小说不存在');
    }

    const title = SUPPORTED_BOOKS[book.slug];

    if (!title) {
        throw fail(400, '该小说的AI知识库尚未构建');
    }

    const result = await requestAI('/api/novels');

    const target = result.novels.find(
        item => item.title === title
            && item.is_sample
            && item.analysis_progress >= 1
    );

    if (!target) {
        throw fail(503, '对应的AI知识库尚未就绪');
    }

    return target;
}

// 使用原项目接口创建对话
async function createConversation(novel, userId) {
    const result = await requestAI(
        `/api/novels/${novel.id}/conversations`,
        {
            method: 'POST',
            body: JSON.stringify({
                title: '鸿蒙阅读助手'
            })
        }
    );

    if (!result.id) {
        throw fail(502, 'AI Reader未返回对话ID');
    }

    const conversation = {
        id: result.id,
        novelId: novel.id,
        userId,
        busy: false,
        ws: null,
        idleTimer: null
    };

    conversations.set(result.id, conversation);

    return conversation;
}

// 仅转换通信协议，不修改问题和检索逻辑
function askAI(conversation, question, emit = null, signal = null) {
    return new Promise((resolve, reject) => {
        clearTimeout(conversation.idleTimer);

        let ws = conversation.ws;

        if (!ws || ws.readyState !== WebSocket.OPEN) {
            const wsBase = AI_BASE.replace(/^http/, 'ws');

            ws = new WebSocket(
                `${wsBase}/ws/chat/${randomUUID()}`
            );

            conversation.ws = ws;
        }

        let answer = '';
        let sources = [];
        let finished = false;

        const timer = setTimeout(() => {
            finish(fail(504, 'AI回答超时'));
        }, 240000);

        function finish(error) {
            if (finished) return;
            finished = true;

            clearTimeout(timer);
            if (signal) {
                signal.removeEventListener('abort', onAbort);
            }

            ws.onmessage = null;
            ws.onopen = null;
            ws.onerror = null;
            ws.onclose = null;

            if (error) {
                ws.close();
                conversation.ws = null;
                reject(error);
                return;
            }

            // 保留原连接用于连续追问。
            // 空闲五分钟后自动关闭连接。
            conversation.idleTimer = setTimeout(() => {
                ws.close();
                if (conversation.ws === ws) {
                    conversation.ws = null;
                }
            }, 300000);

            resolve({ answer, sources });
        }

        function sendQuestion() {
            try {
                ws.send(JSON.stringify({
                    novel_id: conversation.novelId,
                    question,
                    conversation_id: conversation.id
                }));
            } catch (error) {
                finish(fail(502, '发送AI问题失败'));
            }
        }

        ws.onmessage = event => {
            try {
                const msg = JSON.parse(event.data);

                if (msg.type === 'token') {
                    answer += msg.content;

                    if (emit) {
                        emit({
                            type: 'token',
                            content: msg.content
                        });
                    }

                } else if (msg.type === 'sources') {
                    sources = msg.chapters;

                    if (emit) {
                        emit({
                            type: 'sources',
                            chapters: sources
                        });
                    }
                } else if (msg.type === 'done') {
                    finish(null);
                } else if (msg.type === 'error') {
                    console.error('[AI Reader]', msg.message);
                    finish(fail(502, 'AI Reader问答失败'));
                }
            } catch (error) {
                finish(fail(502, 'AI响应解析失败'));
            }
        };

        ws.onerror = () => {
            finish(fail(503, '无法连接AI Reader'));
        };

        ws.onclose = () => {
            finish(fail(502, 'AI连接提前关闭'));
        };

        function onAbort() {
            finish(fail(499, 'AI client disconnected'));
        }

        if (signal) {
            if (signal.aborted) {
                onAbort();
                return;
            }

            signal.addEventListener(
                'abort', onAbort, { once: true }
            );
        }

        if (ws.readyState === WebSocket.OPEN) {
            sendQuestion();
        } else {
            ws.onopen = sendQuestion;
        }
    });
}

// 注册供仓颉客户端调用的 HTTP 接口
function normalizeChapterTitle(title) {
    return String(title || '')
        .normalize('NFKC')
        .trim()
        .replace(
            /^第[0-9零〇一二两三四五六七八九十百千万]+[回章]\s*/,
            ''
        )
        .replace(/[^\p{L}\p{N}]/gu, '');
}

function registerAiRoutes(app, db, requireAuth) {

    require('./ai_import').registerImportRoutes(
        app, db, requireAuth
    );


    // Read the original chapter used by AI Reader.
    app.get(
        '/api/ai/source/:novelId/:chapterNo',
        requireAuth,
        async (req, res) => {

        try {
            const novelId = Number(req.params.novelId);
            const chapterNo = Number(req.params.chapterNo);

            if (!Number.isSafeInteger(novelId)
                || novelId <= 0
                || !Number.isSafeInteger(chapterNo)
                || chapterNo <= 0) {
                throw fail(400, '章节参数无效');
            }

            const novel = await resolveNovel(db, novelId);

            if (chapterNo > novel.total_chapters) {
                throw fail(404, '来源章节不存在');
            }

            const chapter = await requestAI(
                `/api/novels/${novel.id}/chapters/${chapterNo}`
            );

            if (typeof chapter.content !== 'string'
                || !chapter.content.trim()) {
                throw fail(404, '该来源章节暂无正文');
            }

            const localChapters = db.prepare(`
                SELECT chapter_no AS chapterNo, title
                FROM chapters
                WHERE novel_id = ?
                ORDER BY chapter_no
            `).all(novelId);

            const aiTitle = normalizeChapterTitle(
                chapter.title
            );

            const matches = aiTitle.length > 0
                ? localChapters.filter(item =>
                    normalizeChapterTitle(item.title)
                        === aiTitle
                )
                : [];

            // Only accept a unique normalized title match.
            // Never guess from chapter number alone.
            const localChapter = matches.length === 1
                ? matches[0].chapterNo
                : 0;

            console.log(
                '[AI Source]',
                novel.title,
                'AI chapter:', chapterNo,
                'Local chapter:', localChapter || 'unmatched'
            );

            res.json({
                novelId,
                novelTitle: novel.title,
                sourceChapter: chapterNo,
                title: chapter.title || `第${chapterNo}章`,
                content: chapter.content,
                localChapter,
                matched: localChapter > 0
            });

        } catch (error) {

            console.error('[AI Source]', error.message);

            res.status(error.status || 503).json({
                error: error.status
                    ? error.message
                    : '来源原文暂时不可用'
            });
        }
    });


    app.post(
        ['/api/ai/chat', '/api/ai/chat/stream'],
        requireAuth,
        async (req, res) => {

        const streaming =
            req.path === '/api/ai/chat/stream';

        const controller = streaming
            ? new AbortController()
            : null;

        if (controller) {
            res.once('close', () => {
                if (!res.writableEnded) {
                    controller.abort();
                }
            });
        }

        let conversation;
        let acquired = false;

        try {
            const novelId = Number(req.body?.novelId);
            const question = req.body?.question;
            const conversationId = req.body?.conversationId;

            if (!Number.isSafeInteger(novelId) || novelId <= 0) {
                throw fail(400, '小说ID无效');
            }

            if (typeof question !== 'string'
                || !question.trim()
                || question.length > 2000) {
                throw fail(400, '请输入有效的问题');
            }

            const novel = await resolveNovel(db, novelId);

            if (conversationId) {
                conversation = conversations.get(conversationId);

                if (!conversation
                    || conversation.userId !== req.user.id
                    || conversation.novelId !== novel.id) {
                    throw fail(404, '对话不存在，请开启新对话');
                }
            } else {
                conversation = await createConversation(
                    novel,
                    req.user.id
                );
            }

            if (conversation.busy) {
                throw fail(409, '上一条问题尚未回答完成');
            }

            conversation.busy = true;
            acquired = true;

            const start = Date.now();

            console.log('[AI] Question:', novel.title, question);

            const emit = streaming
                ? message => {
                    if (res.destroyed || res.writableEnded) {
                        throw fail(499, 'AI client disconnected');
                    }

                    res.write(
                        JSON.stringify(message) + '\n'
                    );
                }
                : null;

            if (streaming) {
                if (res.destroyed) {
                    throw fail(499, 'AI client disconnected');
                }

                res.status(200);

                res.setHeader(
                    'Content-Type',
                    'application/x-ndjson; charset=utf-8'
                );

                res.setHeader(
                    'Cache-Control',
                    'no-cache, no-transform'
                );

                res.setHeader(
                    'Connection',
                    'close'
                );

                res.setHeader(
                    'X-Accel-Buffering',
                    'no'
                );

                res.flushHeaders();

                emit({
                    type: 'start',
                    novelId,
                    novelTitle: novel.title,
                    conversationId: conversation.id
                });
            }

            const result = await askAI(
                conversation,
                question,
                emit,
                controller ? controller.signal : null
            );

            const elapsedMs = Date.now() - start;

            console.log('[AI] Completed:', elapsedMs, 'ms');

            if (streaming) {
                emit({
                    type: 'done',
                    conversationId: conversation.id,
                    elapsedMs
                });

                res.end();
                return;
            }

            res.json({
                novelId,
                novelTitle: novel.title,
                conversationId: conversation.id,
                answer: result.answer,
                sources: result.sources,
                elapsedMs
            });

        } catch (error) {
            console.error('[AI]', error.message);

            if (res.destroyed || res.writableEnded) {
                return;
            }

            if (streaming && res.headersSent) {
                res.end(JSON.stringify({
                    type: 'error',
                    message: error.message
                }) + '\n');

                return;
            }

            res.status(error.status || 503).json({
                error: error.status
                    ? error.message
                    : 'AI服务暂时不可用'
            });
        } finally {
            if (acquired) conversation.busy = false;
        }
    });
}

module.exports = registerAiRoutes;