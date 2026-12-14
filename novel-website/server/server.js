'use strict';

const path = require('path');
const crypto = require('crypto');
const express = require('express');
const bcrypt = require('bcryptjs');
const db = require('./db');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const ROOT = path.join(__dirname, '..');

const sessions = new Map();
const TOKEN_TTL = 1000 * 60 * 60 * 24 * 7;

function createSession(user) {
    const token = crypto.randomBytes(32).toString('hex');
    sessions.set(token, { id: user.id, username: user.username, exp: Date.now() + TOKEN_TTL });
    return token;
}

function getUserFromReq(req) {
    const auth = req.headers.authorization || '';
    if (!auth.startsWith('Bearer ')) return null;
    const token = auth.slice(7);
    const s = sessions.get(token);
    if (!s || s.exp < Date.now()) {
        if (s) sessions.delete(token);
        return null;
    }
    return { id: s.id, username: s.username, token };
}

function requireAuth(req, res, next) {
    const user = getUserFromReq(req);
    if (!user) return res.status(401).json({ error: '未登录或登录已过期' });
    req.user = user;
    next();
}


// ===== Administrator access =====

const isAdmin = require('./admin_access')(db);

function requireAdmin(req, res, next) {
    return requireAuth(req, res, () => {
        if (!isAdmin(req.user.id)) {
            return res.status(403).json({
                error: '仅管理员可以执行此操作'
            });
        }

        next();
    });
}

// Protect expensive operations before route registration.

app.post(
    '/api/novels/import-txt',
    requireAdmin
);

app.post(
    '/api/ai/import/:novelId',
    requireAdmin
);

app.post('/api/register', (req, res) => {
    const username = (req.body.username || '').trim();
    const password = req.body.password || '';
    if (!username || username.length < 2 || username.length > 20) {
        return res.status(400).json({ error: '用户名需 2-20 个字符' });
    }
    if (!password || password.length < 6) {
        return res.status(400).json({ error: '密码至少 6 个字符' });
    }

    const exists = db.prepare('SELECT id FROM users WHERE username = ?').get(username);
    if (exists) return res.status(409).json({ error: '该用户名已被注册' });

    const hash = bcrypt.hashSync(password, 10);
    const info = db.prepare('INSERT INTO users (username, password_hash) VALUES (?, ?)').run(username, hash);
    const user = { id: info.lastInsertRowid, username };
    const token = createSession(user);
    res.json({ token, user: { id: user.id, username: user.username, isAdmin: isAdmin(user.id) } });
});

app.post('/api/login', (req, res) => {
    const username = (req.body.username || '').trim();
    const password = req.body.password || '';
    if (!username || !password) return res.status(400).json({ error: '请输入用户名和密码' });

    const row = db.prepare('SELECT id, username, password_hash FROM users WHERE username = ?').get(username);
    if (!row) return res.status(401).json({ error: '用户名或密码错误' });

    if (!bcrypt.compareSync(password, row.password_hash)) {
        return res.status(401).json({ error: '用户名或密码错误' });
    }

    const user = { id: row.id, username: row.username };
    const token = createSession(user);
    res.json({ token, user: { id: user.id, username: user.username, isAdmin: isAdmin(user.id) } });
});

app.post('/api/change-password', requireAuth, (req, res) => {
    const { oldPassword, newPassword } = req.body || {};

    if (typeof oldPassword !== 'string' ||
        typeof newPassword !== 'string' ||
        !oldPassword) {
        return res.status(400).json({
            error: '请输入当前密码和新密码'
        });
    }

    if (newPassword.length < 6 ||
        Buffer.byteLength(newPassword, 'utf8') > 72 ||
        /[\u0000-\u001f]/.test(newPassword)) {
        return res.status(400).json({
            error: '新密码至少6个字符，最多72字节，且不能包含控制字符'
        });
    }

    const row = db.prepare(
        'SELECT password_hash FROM users WHERE id = ?'
    ).get(req.user.id);

    if (!row || !bcrypt.compareSync(oldPassword, row.password_hash)) {
        return res.status(400).json({
            error: '当前密码错误'
        });
    }

    if (bcrypt.compareSync(newPassword, row.password_hash)) {
        return res.status(400).json({
            error: '新密码不能与当前密码相同'
        });
    }

    const hash = bcrypt.hashSync(newPassword, 10);

    db.prepare(
        'UPDATE users SET password_hash = ? WHERE id = ?'
    ).run(hash, req.user.id);

    for (const [token, session] of sessions) {
        if (session.id === req.user.id) {
            sessions.delete(token);
        }
    }

    res.json({ ok: true });
});

app.get('/api/me', (req, res) => {
    const user = getUserFromReq(req);
    if (!user) return res.status(401).json({ error: '未登录' });
    res.json({ user: { id: user.id, username: user.username, isAdmin: isAdmin(user.id) } });
});

app.post('/api/logout', (req, res) => {
    const auth = req.headers.authorization || '';
    if (auth.startsWith('Bearer ')) sessions.delete(auth.slice(7));
    res.json({ ok: true });
});


// ===== Administrator novel deletion =====

db.exec(`
    CREATE TABLE IF NOT EXISTS deleted_novels (
        novel_id INTEGER PRIMARY KEY,
        deleted_by INTEGER NOT NULL,
        deleted_at TEXT NOT NULL
            DEFAULT CURRENT_TIMESTAMP
    )
`);

const isNovelDeleted = db.prepare(`
    SELECT novel_id
    FROM deleted_novels
    WHERE novel_id = ?
`);

app.delete('/api/novels/:id', requireAdmin, (req, res) => {

    const id = Number(req.params.id);

    if (!Number.isSafeInteger(id) || id <= 0) {
        return res.status(400).json({
            error: '无效的小说ID'
        });
    }

    const novel = db.prepare(`
        SELECT id, slug, title
        FROM novels
        WHERE id = ?
    `).get(id);

    if (!novel) {
        return res.status(404).json({
            error: '小说不存在'
        });
    }

    // Protect the original built-in books.
    if (!novel.slug.startsWith('imported-')) {
        return res.status(403).json({
            error: '内置小说暂不允许删除'
        });
    }

    const removeNovel = db.transaction(() => {

        db.prepare(`
            INSERT OR IGNORE INTO deleted_novels
                (novel_id, deleted_by)
            VALUES (?, ?)
        `).run(id, req.user.id);

        // Remove from all users' bookshelves.
        db.prepare(`
            DELETE FROM bookshelf
            WHERE novel_id = ?
        `).run(id);
    });

    removeNovel();

    console.log(
        '[Novel Deleted]',
        id,
        novel.title,
        'admin:', req.user.id
    );

    res.json({
        ok: true,
        novelId: id,
        novelTitle: novel.title
    });
});

// Prevent access to deleted books through online APIs.
// Keep the original data and AI knowledge for restoration.

app.use((req, res, next) => {

    let path;

    try {
        path = decodeURIComponent(req.path);
    } catch {
        return res.status(400).json({
            error: '无效的请求路径'
        });
    }

    const match = path.match(
        /^\/api\/(?:novels|bookshelf|ai\/(?:status|import|source))\/(\d+)/i
    );

    let id = match ? Number(match[1]) : 0;

    if (/^\/api\/ai\/chat(?:\/stream)?\/?$/i.test(path)) {
        id = Number(req.body?.novelId);
    }

    if (Number.isSafeInteger(id) &&
        id > 0 &&
        isNovelDeleted.get(id)) {

        return res.status(404).json({
            error: '该小说已从书库删除'
        });
    }

    next();
});

app.get('/api/novels/:id/comments', (req, res) => {
    const novelId = parseInt(req.params.id, 10);
    if (Number.isNaN(novelId)) return res.status(400).json({ error: '无效的小说 ID' });

    const rows = db.prepare(
        'SELECT id, novel_id AS novelId, username, content, created_at AS createdAt FROM comments WHERE novel_id = ? ORDER BY id DESC'
    ).all(novelId);
    res.json({ comments: rows });
});

app.post('/api/novels/:id/comments', requireAuth, (req, res) => {
    const novelId = parseInt(req.params.id, 10);
    if (Number.isNaN(novelId)) return res.status(400).json({ error: '无效的小说 ID' });
    const content = (req.body.content || '').trim();
    if (!content) return res.status(400).json({ error: '评论内容不能为空' });
    if (content.length > 500) return res.status(400).json({ error: '评论内容不能超过 500 字' });

    const info = db.prepare(
        'INSERT INTO comments (novel_id, user_id, username, content) VALUES (?, ?, ?, ?)'
    ).run(novelId, req.user.id, req.user.username, content);

    const row = db.prepare(
        'SELECT id, novel_id AS novelId, username, content, created_at AS createdAt FROM comments WHERE id = ?'
    ).get(info.lastInsertRowid);
    res.json({ comment: row });
});

app.delete('/api/comments/:id', requireAuth, (req, res) => {
    const cid = parseInt(req.params.id, 10);
    if (Number.isNaN(cid)) return res.status(400).json({ error: '无效的评论 ID' });

    const row = db.prepare('SELECT user_id AS userId FROM comments WHERE id = ?').get(cid);
    if (!row) return res.status(404).json({ error: '评论不存在' });
    if (row.userId !== req.user.id) return res.status(403).json({ error: '只能删除自己的评论' });

    db.prepare('DELETE FROM comments WHERE id = ?').run(cid);
    res.json({ ok: true });
});

// ===== 书架 =====
app.get('/api/bookshelf', requireAuth, (req, res) => {
    const rows = db.prepare(
        'SELECT novel_id AS novelId, created_at AS createdAt FROM bookshelf WHERE user_id = ? ORDER BY id DESC'
    ).all(req.user.id);
    res.json({ bookshelf: rows });
});

app.post('/api/bookshelf/:novelId', requireAuth, (req, res) => {
    const novelId = parseInt(req.params.novelId, 10);
    if (Number.isNaN(novelId)) return res.status(400).json({ error: '无效的小说 ID' });

    try {
        db.prepare('INSERT INTO bookshelf (user_id, novel_id) VALUES (?, ?)').run(req.user.id, novelId);
        res.json({ ok: true, inShelf: true });
    } catch (err) {
        if (err.code === 'SQLITE_CONSTRAINT_UNIQUE') {
            return res.json({ ok: true, inShelf: true, already: true });
        }
        throw err;
    }
});

app.delete('/api/bookshelf/:novelId', requireAuth, (req, res) => {
    const novelId = parseInt(req.params.novelId, 10);
    if (Number.isNaN(novelId)) return res.status(400).json({ error: '无效的小说 ID' });

    db.prepare('DELETE FROM bookshelf WHERE user_id = ? AND novel_id = ?').run(req.user.id, novelId);
    res.json({ ok: true, inShelf: false });
});

// ===== Reader APIs =====
const bookRows = () => db.prepare(`SELECT n.id,n.slug,n.title,n.author,n.category,n.word_count AS wordCount,
 n.description AS desc,n.cover_start AS coverStart,n.cover_end AS coverEnd,
 (SELECT COUNT(*) FROM chapters c WHERE c.novel_id=n.id) AS chapterCount
 FROM novels n
 WHERE NOT EXISTS (
     SELECT 1 FROM deleted_novels d
     WHERE d.novel_id = n.id
 )
 ORDER BY CASE n.slug WHEN 'hongloumeng' THEN 1 WHEN 'sanguoyanyi' THEN 2 WHEN 'shuihuzhuan' THEN 3 WHEN 'xiyouji' THEN 4 ELSE 5 END,n.id`).all();
function validId(value) { return /^\d+$/.test(value) && Number.isSafeInteger(Number(value)) && Number(value)>0; }
app.get('/api/novels', (req, res) => res.json({ novels: bookRows() }));
app.get('/api/novels/:id/chapters', (req, res) => {
    if (!validId(req.params.id)) return res.status(400).json({ error: '无效的小说 ID' });
    const id = Number(req.params.id);
    if (!db.prepare('SELECT 1 FROM novels WHERE id=?').get(id)) return res.status(404).json({ error: '小说不存在' });
    const chapters = db.prepare('SELECT chapter_no AS chapterNo,title FROM chapters WHERE novel_id=? ORDER BY chapter_no').all(id);
    res.json({ novelId: id, chapters });
});
app.get('/api/novels/:id/chapters/:chapterNo', (req, res) => {
    if (!validId(req.params.id) || !validId(req.params.chapterNo)) return res.status(400).json({ error: '无效的小说或章节编号' });
    const id = Number(req.params.id), no = Number(req.params.chapterNo);
    const chapter = db.prepare('SELECT novel_id AS novelId,chapter_no AS chapterNo,title,content FROM chapters WHERE novel_id=? AND chapter_no=?').get(id,no);
    if (!chapter) return res.status(404).json({ error: '章节不存在' });
    res.json(chapter);
});
// Compatibility with the existing Cangjie NovelParser (unquoted keys, one book per line).
// Original js/data.js remains untouched and is used until books have been imported.
app.get('/js/data.js', (req,res,next) => {
    const books = bookRows();
    if (!books.length) return next();
    const q = value => JSON.stringify(value);
    const lines = books.map(b => `    { id: ${b.id}, title: ${q(b.title)}, author: ${q(b.author)}, category: ${q(b.category)}, wordCount: ${b.wordCount}, cover: [${q(b.coverStart)}, ${q(b.coverEnd)}], desc: ${q(b.desc)} }`);
    res.set('Cache-Control','no-store');
    res.type('application/javascript').send('const NOVELS = [\n'+lines.join(',\n')+'\n];\nconst CATEGORIES = ["全部", "古典小说"];\n');
});


// ===== Reading Progress APIs =====

db.exec(`
    CREATE TABLE IF NOT EXISTS reading_progress (
        user_id INTEGER NOT NULL
            REFERENCES users(id) ON DELETE CASCADE,
        novel_id INTEGER NOT NULL
            REFERENCES novels(id) ON DELETE CASCADE,
        chapter_no INTEGER NOT NULL CHECK(chapter_no > 0),
        scroll_ratio REAL NOT NULL DEFAULT 0
            CHECK(scroll_ratio BETWEEN 0 AND 1),
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY(user_id, novel_id)
    );
`);

// 获取指定小说的阅读进度
app.get('/api/novels/:id/progress', requireAuth, (req, res) => {
    if (!validId(req.params.id)) {
        return res.status(400).json({ error: '无效的小说ID' });
    }

    const progress = db.prepare(`
        SELECT
            novel_id AS novelId,
            chapter_no AS chapterNo,
            scroll_ratio AS scrollRatio,
            updated_at AS updatedAt
        FROM reading_progress
        WHERE user_id = ? AND novel_id = ?
    `).get(req.user.id, Number(req.params.id));

    res.json({
        progress: progress || null
    });
});

// 保存或更新阅读进度
app.post('/api/novels/:id/progress', requireAuth, (req, res) => {
    if (!validId(req.params.id)) {
        return res.status(400).json({ error: '无效的小说ID' });
    }

    const novelId = Number(req.params.id);
    const chapterNo = req.body.chapterNo;
    const scrollRatio = req.body.scrollRatio ?? 0;

    if (!Number.isSafeInteger(chapterNo) || chapterNo < 1) {
        return res.status(400).json({ error: '无效的章节编号' });
    }

    if (
        typeof scrollRatio !== 'number' ||
        !Number.isFinite(scrollRatio) ||
        scrollRatio < 0 ||
        scrollRatio > 1
    ) {
        return res.status(400).json({ error: '无效的阅读进度' });
    }

    const chapter = db.prepare(`
        SELECT 1 FROM chapters
        WHERE novel_id = ? AND chapter_no = ?
    `).get(novelId, chapterNo);

    if (!chapter) {
        return res.status(404).json({ error: '章节不存在' });
    }

    db.prepare(`
        INSERT INTO reading_progress (
            user_id,
            novel_id,
            chapter_no,
            scroll_ratio
        )
        VALUES (?, ?, ?, ?)
        ON CONFLICT(user_id, novel_id)
        DO UPDATE SET
            chapter_no = excluded.chapter_no,
            scroll_ratio = excluded.scroll_ratio,
            updated_at = CURRENT_TIMESTAMP
    `).run(
        req.user.id,
        novelId,
        chapterNo,
        scrollRatio
    );

    res.json({
        ok: true,
        novelId,
        chapterNo,
        scrollRatio
    });
});

// 获取用户全部阅读历史
app.get('/api/reading-history', requireAuth, (req, res) => {
    const history = db.prepare(`
        SELECT
            p.novel_id AS novelId,
            n.title AS novelTitle,
            p.chapter_no AS chapterNo,
            c.title AS chapterTitle,
            p.scroll_ratio AS scrollRatio,
            p.updated_at AS updatedAt
        FROM reading_progress p
        JOIN novels n ON p.novel_id = n.id
        JOIN chapters c
            ON c.novel_id = p.novel_id
            AND c.chapter_no = p.chapter_no
        WHERE p.user_id = ?
        ORDER BY p.updated_at DESC
    `).all(req.user.id);

    res.json({ history });
});

const registerAiRoutes = require('./ai_adapter');
registerAiRoutes(app, db, requireAuth);

app.use(express.static(ROOT));

app.use((err, req, res, next) => {
    console.error('[SERVER ERROR]', err);
    res.status(500).json({ error: '服务器内部错误' });
});

app.listen(PORT, () => {
    console.log(`\n  阅卷小说服务已启动`);
    console.log(`  访问地址: http://localhost:${PORT}`);
    console.log(`  数据库:   ${path.join(__dirname, 'novel.db')}\n`);
});