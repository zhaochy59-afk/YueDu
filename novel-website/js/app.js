(function () {
    'use strict';

    // ===== 应用状态 =====
    const state = {
        category: '全部',
        searchType: 'title',
        keyword: '',
        sort: 'default',
        shelfMode: false,
        shelfIds: new Set()
    };

    // ===== DOM 引用 =====
    const els = {
        navCategories: document.getElementById('navCategories'),
        searchInput: document.getElementById('searchInput'),
        searchBtn: document.getElementById('searchBtn'),
        novelGrid: document.getElementById('novelGrid'),
        emptyState: document.getElementById('emptyState'),
        currentCategory: document.getElementById('currentCategory'),
        resultCount: document.getElementById('resultCount'),
        modalOverlay: document.getElementById('modalOverlay'),
        modalBody: document.getElementById('modalBody'),
        modalClose: document.getElementById('modalClose'),
        toast: document.getElementById('toast')
    };

    // ===== 工具函数 =====
    function formatWordCount(count) {
        if (count >= 10000) {
            const wan = count / 10000;
            return (wan >= 100 ? Math.round(wan) : wan.toFixed(1)) + '万字';
        }
        return count + '字';
    }

    function escapeHtml(str) {
        const div = document.createElement('div');
        div.textContent = str;
        return div.innerHTML;
    }

    let toastTimer = null;
    function showToast(msg) {
        clearTimeout(toastTimer);
        els.toast.textContent = msg;
        els.toast.className = 'toast show';
        toastTimer = setTimeout(() => {
            els.toast.className = 'toast';
        }, 2200);
    }

    // ===== 渲染类型导航 =====
    function renderCategories() {
        els.navCategories.innerHTML = CATEGORIES.map(cat => `
            <button class="nav-cat-item ${cat === state.category ? 'active' : ''}" data-cat="${escapeHtml(cat)}">${escapeHtml(cat)}</button>
        `).join('');
    }

    // ===== 过滤 + 排序 =====
    function getFilteredNovels() {
        let list = NOVELS.slice();

        // 书架视图：只显示书架中的小说
        if (state.shelfMode) {
            list = list.filter(n => state.shelfIds.has(n.id));
            list.sort((a, b) => a.id - b.id);
            return list;
        }

        // 类型筛选
        if (state.category !== '全部') {
            list = list.filter(n => n.category === state.category);
        }

        // 关键词搜索
        const kw = state.keyword.trim().toLowerCase();
        if (kw) {
            if (state.searchType === 'title') {
                list = list.filter(n => n.title.toLowerCase().includes(kw));
            } else {
                list = list.filter(n => n.author.toLowerCase().includes(kw));
            }
        }

        // 排序
        switch (state.sort) {
            case 'words-desc':
                list.sort((a, b) => b.wordCount - a.wordCount);
                break;
            case 'words-asc':
                list.sort((a, b) => a.wordCount - b.wordCount);
                break;
            case 'title':
                list.sort((a, b) => a.title.localeCompare(b.title, 'zh-CN'));
                break;
            default:
                list.sort((a, b) => a.id - b.id);
        }

        return list;
    }

    // ===== 渲染小说卡片 =====
    function renderNovels() {
        const list = getFilteredNovels();

        if (state.shelfMode) {
            els.currentCategory.textContent = '我的书架';
        } else {
            els.currentCategory.textContent = state.category === '全部' ? '全部作品' : state.category;
        }
        els.resultCount.textContent = list.length;

        if (list.length === 0) {
            els.novelGrid.innerHTML = '';
            els.emptyState.style.display = 'block';
            if (state.shelfMode) {
                els.emptyState.querySelector('.empty-icon').textContent = '📖';
                els.emptyState.querySelector('.empty-text').textContent = '书架还是空的';
                els.emptyState.querySelector('.empty-hint').textContent = '在小说详情中点击「加入书架」即可收藏';
            } else {
                els.emptyState.querySelector('.empty-icon').textContent = '📚';
                els.emptyState.querySelector('.empty-text').textContent = '未找到相关小说';
                els.emptyState.querySelector('.empty-hint').textContent = '试试其他关键词或类型吧';
            }
            return;
        }

        els.emptyState.style.display = 'none';

        els.novelGrid.innerHTML = list.map(n => {
            const inShelf = state.shelfIds.has(n.id);
            return `
            <div class="novel-card ${inShelf ? 'in-shelf' : ''}" data-id="${n.id}">
                <div class="book-cover" style="background: linear-gradient(135deg, ${n.cover[0]}, ${n.cover[1]});">
                    <span class="book-cover-badge">${escapeHtml(n.category)}</span>
                    ${inShelf ? '<span class="book-cover-shelf-mark" title="已在书架">★</span>' : ''}
                    <span class="book-cover-title">${escapeHtml(n.title)}</span>
                </div>
                <div class="novel-info">
                    <div class="novel-title">${escapeHtml(n.title)}</div>
                    <div class="novel-author">${escapeHtml(n.author)}</div>
                    <div class="novel-meta">
                        <span class="novel-category-tag">${escapeHtml(n.category)}</span>
                        <span class="novel-words">${formatWordCount(n.wordCount)}</span>
                    </div>
                </div>
            </div>
            `;
        }).join('');
    }

    // ===== 渲染详情弹窗 =====
    function openModal(id) {
        stopProgress();
        ++readerRequest;
        const novel = NOVELS.find(n => n.id === id);
        if (!novel) return;

        els.modalBody.innerHTML = `
            <div class="modal-header">
                <div class="modal-cover" style="background: linear-gradient(135deg, ${novel.cover[0]}, ${novel.cover[1]});">
                    <span class="modal-cover-title">${escapeHtml(novel.title)}</span>
                </div>
                <div class="modal-info">
                    <h2 class="modal-title">${escapeHtml(novel.title)}</h2>
                    <div class="modal-meta-row">
                        <span class="modal-meta-item">作者：<strong>${escapeHtml(novel.author)}</strong></span>
                        <span class="modal-meta-item">字数：<strong>${formatWordCount(novel.wordCount)}</strong></span>
                    </div>
                    <span class="modal-category-tag">${escapeHtml(novel.category)}</span>
                </div>
            </div>
            <div class="modal-desc-section">
                <h3 class="modal-desc-title">内容简介</h3>
                <p class="modal-desc">${escapeHtml(novel.desc)}</p>
            </div>
            <div class="modal-actions">
                <button class="modal-btn modal-btn-primary" id="startReadBtn">开始阅读</button>
                <button class="modal-btn modal-btn-secondary" id="addShelfBtn">加入书架</button>
            </div>
            <div class="modal-comments-section">
                <h3 class="modal-desc-title">读者评论 <span class="comment-count" id="commentCount">(0)</span></h3>
                <div class="comment-write" id="commentWrite">
                    <textarea class="comment-textarea" id="commentText" maxlength="500" placeholder="登录后即可发表评论，说说你对这本书的看法…"></textarea>
                    <div class="comment-write-bar">
                        <span class="comment-counter" id="commentCounter">0/500</span>
                        <button class="comment-submit" id="commentSubmit">发表评论</button>
                    </div>
                </div>
                <div class="comment-list" id="commentList">
                    <div class="comment-loading">加载中…</div>
                </div>
            </div>
        `;

        els.modalOverlay.classList.add('show');

        document.getElementById('startReadBtn').addEventListener('click', () => {
            openReaderContents(novel);
        });
        initShelfButton(novel);

        initComments(novel.id);
        addContinueButton(novel);
    }


    // ===== 正文阅读 =====
    let readerRequest = 0;

    async function readerJson(path) {
        const response = await fetch(path, { cache: 'no-store' });
        if (!response.ok) {
            throw new Error(`请求失败 (${response.status})`);
        }
        return response.json();
    }

    function readerPanel(novel) {
        stopProgress();
        const panel = document.createElement('section');
        panel.style.cssText = 'padding:24px 28px 32px;background:#faf6ec;color:#302b23;min-height:320px;';

        const back = document.createElement('button');
        back.className = 'modal-btn modal-btn-secondary';
        back.textContent = '返回书籍详情';
        back.style.marginRight = '40px';
        back.onclick = () => openModal(novel.id);
        panel.appendChild(back);

        const heading = document.createElement('h2');
        heading.textContent = novel.title;
        heading.style.cssText = 'margin:20px 0;font-size:24px;';
        panel.appendChild(heading);

        const body = document.createElement('div');
        panel.appendChild(body);

        els.modalBody.replaceChildren(panel);
        els.modalBody.scrollTop = 0;
        return body;
    }

    function readerButton(label, onClick, disabled = false) {
        const button = document.createElement('button');
        button.className = 'modal-btn modal-btn-secondary';
        button.textContent = label;
        button.disabled = disabled;
        button.style.cssText = 'margin:4px;white-space:normal;';
        if (disabled) button.style.opacity = '0.45';
        button.onclick = onClick;
        return button;
    }

    function readerError(body, err, retry) {
        body.replaceChildren();
        const message = document.createElement('p');
        message.textContent = '加载失败：' + err.message;
        body.append(message, readerButton('重试', retry));
    }

    async function openReaderContents(novel) {
        const token = ++readerRequest;
        const body = readerPanel(novel);
        body.textContent = '正在加载章节目录…';

        try {
            const data = await readerJson(
                `/api/novels/${novel.id}/chapters`
            );

            if (token !== readerRequest) return;

            if (!Array.isArray(data.chapters)) {
                throw new Error('章节目录格式错误');
            }

            const chapters = data.chapters;
            body.replaceChildren();

            const heading = document.createElement('h3');
            heading.textContent = `章节目录 · 共 ${chapters.length} 回`;
            body.appendChild(heading);

            if (!chapters.length) {
                body.append('暂无正文');
                return;
            }

            const list = document.createElement('div');
            list.style.cssText = 'display:grid;gap:8px;margin-top:14px;';

            chapters.forEach((chapter, index) => {
                const button = readerButton(
                    chapter.title,
                    () => openReaderChapter(novel, chapters, index)
                );

                button.style.cssText += 'text-align:left;padding:12px;margin:0;background:white;border:1px solid #ded5c5;border-radius:8px;';
                list.appendChild(button);
            });

            body.appendChild(list);

        } catch (err) {
            if (token === readerRequest) {
                readerError(
                    body,
                    err,
                    () => openReaderContents(novel)
                );
            }
        }
    }

    async function openReaderChapter(novel, chapters, index, resumeRatio = 0) {
        if (index < 0 || index >= chapters.length) return;

        const token = ++readerRequest;
        const body = readerPanel(novel);

        const nav = () => {
            const row = document.createElement('div');
            row.style.cssText = 'display:flex;flex-wrap:wrap;gap:6px;justify-content:space-between;margin:12px 0;';

            row.append(
                readerButton(
                    '上一回',
                    () => openReaderChapter(novel, chapters, index - 1),
                    index === 0
                ),
                readerButton(
                    '目录',
                    () => openReaderContents(novel)
                ),
                readerButton(
                    '下一回',
                    () => openReaderChapter(novel, chapters, index + 1),
                    index === chapters.length - 1
                )
            );

            return row;
        };

        body.appendChild(nav());

        const article = document.createElement('article');
        article.textContent = '正在加载正文…';
        body.appendChild(article);

        try {
            const data = await readerJson(
                `/api/novels/${novel.id}/chapters/${chapters[index].chapterNo}`
            );

            if (token !== readerRequest) return;

            if (typeof data.content !== 'string' || !data.content.trim()) {
                throw new Error('正文为空或格式错误');
            }

            const title = document.createElement('h3');
            title.textContent = data.title || chapters[index].title;
            title.style.cssText = 'font-size:20px;line-height:1.6;margin:18px 0;';

            const text = document.createElement('div');
            text.style.cssText = 'white-space:pre-wrap;overflow-wrap:anywhere;font-size:18px;line-height:1.9;';
            text.textContent = data.content;

            article.replaceChildren(title, text);
            article.prepend(buildReaderSettings(text));
            body.appendChild(nav());
            startProgress(novel, chapters[index].chapterNo, resumeRatio, body);

        } catch (err) {
            if (token === readerRequest) {
                readerError(
                    article,
                    err,
                    () => openReaderChapter(novel, chapters, index)
                );
            }
        }
    }


    // ===== Web Reading Progress V1 =====
    let activeProgress = null;
    let progressQueue = Promise.resolve();

    function progressToken() {
        return window.Auth?.getUser()
            ? localStorage.getItem('novel_token')
            : null;
    }

    async function progressApi(id, token, payload) {
        const response = await fetch(`/api/novels/${id}/progress`, {
            method: payload ? 'POST' : 'GET',
            headers: {
                Authorization: `Bearer ${token}`,
                'Content-Type': 'application/json'
            },
            body: payload ? JSON.stringify(payload) : undefined,
            cache: 'no-store',
            keepalive: !!payload
        });

        if (!response.ok) {
            throw new Error(`进度接口错误 (${response.status})`);
        }

        return response.json();
    }

    function flushProgress() {
        const p = activeProgress;
        if (!p) return;

        clearTimeout(p.timer);

        if (p.token !== progressToken()) return;

        const el = els.modalBody;
        const max = el.scrollHeight - el.clientHeight;

        const ratio = max > 0
            ? Math.max(0, Math.min(1, el.scrollTop / max))
            : 0;

        if (p.last === ratio) return;

        p.last = ratio;
        p.status.textContent = '正在保存阅读进度…';

        progressQueue = progressQueue.then(async () => {
            try {
                await progressApi(p.id, p.token, {
                    chapterNo: p.chapterNo,
                    scrollRatio: ratio
                });

                p.status.textContent = '阅读进度已保存';

            } catch (err) {
                if (p.last === ratio) p.last = null;
                p.status.textContent = '保存失败：' + err.message;

                if (activeProgress === p) {
                    showToast(p.status.textContent);
                }
            }
        });
    }

    function stopProgress() {
        if (!activeProgress) return;

        flushProgress();

        els.modalBody.removeEventListener(
            'scroll',
            activeProgress.onScroll
        );

        activeProgress = null;
    }

    function startProgress(novel, chapterNo, ratio, body) {
        const token = progressToken();
        const el = els.modalBody;

        el.scrollTop =
            (el.scrollHeight - el.clientHeight) *
            Math.max(0, Math.min(1, Number(ratio) || 0));

        if (!token) return;

        const status = document.createElement('p');
        status.style.cssText =
            'font-size:13px;color:#777;margin:8px 0;';

        body.appendChild(status);

        el.scrollTop =
            Math.max(0, el.scrollHeight - el.clientHeight) *
            Math.max(0, Math.min(1, Number(ratio) || 0));

        const p = {
            id: novel.id,
            chapterNo: Number(chapterNo),
            token,
            status,
            last: null
        };

        p.onScroll = () => {
            clearTimeout(p.timer);
            p.timer = setTimeout(flushProgress, 600);
        };

        activeProgress = p;

        el.addEventListener('scroll', p.onScroll);

        flushProgress();
    }

    async function addContinueButton(novel) {
        const token = progressToken();
        const start = document.getElementById('startReadBtn');

        if (!start || !token) return;

        const request = readerRequest;

        try {
            await progressQueue;

            const { progress } = await progressApi(novel.id, token);

            if (
                !progress ||
                !start.isConnected ||
                request !== readerRequest ||
                token !== progressToken()
            ) return;

            const btn = readerButton(
                `继续阅读（第${progress.chapterNo}章 · ${Math.round(progress.scrollRatio * 100)}%）`,
                async () => {
                    btn.disabled = true;

                    try {
                        const { chapters } = await readerJson(
                            `/api/novels/${novel.id}/chapters`
                        );

                        if (
                            !btn.isConnected ||
                            request !== readerRequest ||
                            token !== progressToken()
                        ) return;

                        const index = chapters.findIndex(
                            c => Number(c.chapterNo) ===
                                 Number(progress.chapterNo)
                        );

                        if (index < 0) {
                            throw new Error('原阅读章节不存在');
                        }

                        openReaderChapter(
                            novel,
                            chapters,
                            index,
                            progress.scrollRatio
                        );

                    } catch (err) {
                        showToast(err.message);
                        btn.disabled = false;
                    }
                }
            );

            start.after(btn);

        } catch (err) {
            if (start.isConnected && request === readerRequest) {
                showToast('读取进度失败：' + err.message);
            }
        }
    }

    window.addEventListener('pagehide', flushProgress);

    document.addEventListener('visibilitychange', () => {
        if (document.hidden) flushProgress();
    });


    // ===== Reader Settings V1 =====

    const readerSettings = {
        fontSize: 18,
        lineHeight: 1.9
    };

    // 读取上次保存的设置
    try {
        const saved = JSON.parse(
            localStorage.getItem('novel_reader_settings') || '{}'
        );

        if (Number.isFinite(saved.fontSize)) {
            readerSettings.fontSize = Math.max(
                14, Math.min(30, saved.fontSize)
            );
        }

        if (Number.isFinite(saved.lineHeight)) {
            readerSettings.lineHeight = Math.max(
                1.4, Math.min(2.6, saved.lineHeight)
            );
        }
    } catch (err) {}

    function saveReaderSettings() {
        try {
            localStorage.setItem(
                'novel_reader_settings',
                JSON.stringify(readerSettings)
            );
        } catch (err) {
            showToast('阅读设置保存失败');
        }
    }

    function applyReaderSettings(text) {
        text.style.fontSize =
            readerSettings.fontSize + 'px';

        text.style.lineHeight =
            String(readerSettings.lineHeight);
    }

    function buildReaderSettings(text) {
        const panel = document.createElement('div');

        panel.style.cssText =
            'display:flex;flex-wrap:wrap;gap:8px;' +
            'align-items:center;padding:12px 0;' +
            'border-bottom:1px solid #ddd;';

        const fontLabel = document.createElement('span');
        const lineLabel = document.createElement('span');

        function refresh() {
            const el = els.modalBody;
            const distance = el.scrollHeight - el.clientHeight;

            const ratio = distance > 0
                ? el.scrollTop / distance
                : 0;

            applyReaderSettings(text);

            fontLabel.textContent =
                '字号：' + readerSettings.fontSize;

            lineLabel.textContent =
                '行距：' + readerSettings.lineHeight.toFixed(1);

            el.scrollTop =
                Math.max(0, el.scrollHeight - el.clientHeight)
                * ratio;
        }

        function update(fontChange, lineChange) {
            readerSettings.fontSize = Math.max(
                14,
                Math.min(
                    30,
                    readerSettings.fontSize + fontChange
                )
            );

            readerSettings.lineHeight = Math.max(
                1.4,
                Math.min(
                    2.6,
                    Math.round(
                        (readerSettings.lineHeight + lineChange)
                        * 10
                    ) / 10
                )
            );

            refresh();
            saveReaderSettings();
        }

        panel.append(
            fontLabel,
            readerButton('A-', () => update(-2, 0)),
            readerButton('A+', () => update(2, 0)),
            lineLabel,
            readerButton('−', () => update(0, -0.1)),
            readerButton('+', () => update(0, 0.1)),
            readerButton('恢复默认', () => {
                readerSettings.fontSize = 18;
                readerSettings.lineHeight = 1.9;
                refresh();
                saveReaderSettings();
            })
        );

        refresh();

        return panel;
    }

    // ===== 书架按钮 =====
    function initShelfButton(novel) {
        const btn = document.getElementById('addShelfBtn');

        function updateBtn() {
            const inShelf = state.shelfIds.has(novel.id);
            btn.textContent = inShelf ? '✓ 已在书架' : '加入书架';
            btn.classList.toggle('in-shelf', inShelf);
        }

        async function toggle() {
            const user = window.Auth && window.Auth.getUser();
            if (!user) { showToast('请先登录后管理书架'); window.Auth.openAuth('login'); return; }
            btn.disabled = true;
            try {
                const inShelf = state.shelfIds.has(novel.id);
                if (inShelf) {
                    await window.Auth.api.removeBookshelf(novel.id);
                    state.shelfIds.delete(novel.id);
                    showToast(`已将《${novel.title}》移出书架`);
                } else {
                    await window.Auth.api.addBookshelf(novel.id);
                    state.shelfIds.add(novel.id);
                    showToast(`已将《${novel.title}》加入书架`);
                }
                updateBtn();
                if (state.shelfMode) renderNovels();
            } catch (err) {
                showToast(err.message);
            } finally {
                btn.disabled = false;
            }
        }

        btn.addEventListener('click', toggle);
        updateBtn();
    }

    // ===== 评论模块 =====
    function initComments(novelId) {
        const listEl = document.getElementById('commentList');
        const countEl = document.getElementById('commentCount');
        const writeEl = document.getElementById('commentWrite');
        const textEl = document.getElementById('commentText');
        const counterEl = document.getElementById('commentCounter');
        const submitBtn = document.getElementById('commentSubmit');

        function updateWriteUI() {
            const user = window.Auth && window.Auth.getUser();
            if (user) {
                writeEl.classList.remove('guest');
                textEl.placeholder = `以「${user.username}」身份发表评论…`;
            } else {
                writeEl.classList.add('guest');
                textEl.placeholder = '登录后即可发表评论，说说你对这本书的看法…';
            }
        }

        function renderComments(comments) {
            countEl.textContent = `(${comments.length})`;
            if (comments.length === 0) {
                listEl.innerHTML = `<div class="comment-empty">还没有评论，来抢沙发吧～</div>`;
                return;
            }
            const currentUser = window.Auth && window.Auth.getUser();
            listEl.innerHTML = comments.map(c => {
                const mine = currentUser && currentUser.username === c.username;
                return `
                    <div class="comment-item" data-id="${c.id}">
                        <div class="comment-avatar">${escapeHtml(c.username.charAt(0).toUpperCase())}</div>
                        <div class="comment-main">
                            <div class="comment-head">
                                <span class="comment-user">${escapeHtml(c.username)}</span>
                                <span class="comment-time">${escapeHtml(c.createdAt)}</span>
                                ${mine ? `<button class="comment-del" data-del="${c.id}">删除</button>` : ''}
                            </div>
                            <div class="comment-content">${escapeHtml(c.content)}</div>
                        </div>
                    </div>
                `;
            }).join('');
        }

        async function loadComments() {
            try {
                const data = await window.Auth.api.getComments(novelId);
                renderComments(data.comments);
            } catch (err) {
                listEl.innerHTML = `<div class="comment-empty">评论加载失败：${escapeHtml(err.message)}</div>`;
            }
        }

        async function handleSubmit() {
            const content = textEl.value.trim();
            if (!content) { showToast('请输入评论内容'); return; }
            const user = window.Auth && window.Auth.getUser();
            if (!user) { showToast('请先登录'); window.Auth.openAuth('login'); return; }
            submitBtn.disabled = true;
            try {
                await window.Auth.api.addComment(novelId, content);
                textEl.value = '';
                counterEl.textContent = '0/500';
                await loadComments();
                showToast('评论发表成功');
            } catch (err) {
                showToast(err.message);
            } finally {
                submitBtn.disabled = false;
            }
        }

        async function handleDelete(cid) {
            if (!confirm('确认删除这条评论？')) return;
            try {
                await window.Auth.api.deleteComment(cid);
                await loadComments();
                showToast('已删除评论');
            } catch (err) {
                showToast(err.message);
            }
        }

        textEl.addEventListener('input', () => {
            counterEl.textContent = `${textEl.value.length}/500`;
        });
        submitBtn.addEventListener('click', handleSubmit);
        listEl.addEventListener('click', (e) => {
            const delBtn = e.target.closest('[data-del]');
            if (delBtn) handleDelete(parseInt(delBtn.dataset.del, 10));
        });
        textEl.addEventListener('focus', () => {
            const user = window.Auth && window.Auth.getUser();
            if (!user) { window.Auth.openAuth('login'); }
        });

        if (window.Auth && window.Auth.onChange) {
            window.Auth.onChange(() => { updateWriteUI(); loadComments(); });
        }

        updateWriteUI();
        loadComments();
    }

    function closeModal() {
        stopProgress();
        ++readerRequest;
        els.modalOverlay.classList.remove('show');
    }

    // ===== 搜索 =====
    function handleSearch() {
        state.keyword = els.searchInput.value;
        state.shelfMode = false;
        document.getElementById('myShelfBtn') && document.getElementById('myShelfBtn').classList.remove('active');
        renderNovels();
        if (state.keyword.trim()) {
            const field = state.searchType === 'title' ? '书名' : '作者';
            showToast(`按${field}搜索："${state.keyword.trim()}"`);
        }
    }

    // ===== 事件绑定 =====
    function bindEvents() {
        // 类型导航点击
        els.navCategories.addEventListener('click', (e) => {
            const btn = e.target.closest('[data-cat]');
            if (!btn) return;
            state.category = btn.dataset.cat;
            state.shelfMode = false;
            document.getElementById('myShelfBtn') && document.getElementById('myShelfBtn').classList.remove('active');
            renderCategories();
            renderNovels();
        });

        // 搜索类型切换
        document.querySelector('.search-type-switch').addEventListener('click', (e) => {
            const btn = e.target.closest('[data-type]');
            if (!btn) return;
            state.searchType = btn.dataset.type;
            document.querySelectorAll('.search-type-btn').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
            els.searchInput.placeholder = state.searchType === 'title' ? '请输入书名进行搜索' : '请输入作者进行搜索';
            if (state.keyword.trim()) {
                handleSearch();
            }
        });

        // 搜索按钮
        els.searchBtn.addEventListener('click', handleSearch);

        // 搜索框回车
        els.searchInput.addEventListener('keypress', (e) => {
            if (e.key === 'Enter') handleSearch();
        });

        // 排序按钮
        document.querySelector('.sort-bar').addEventListener('click', (e) => {
            const btn = e.target.closest('[data-sort]');
            if (!btn) return;
            state.sort = btn.dataset.sort;
            document.querySelectorAll('.sort-btn').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
            renderNovels();
        });

        // 卡片点击（事件委托）
        els.novelGrid.addEventListener('click', (e) => {
            const card = e.target.closest('[data-id]');
            if (!card) return;
            openModal(parseInt(card.dataset.id, 10));
        });

        // 弹窗关闭
        els.modalClose.addEventListener('click', closeModal);
        els.modalOverlay.addEventListener('click', (e) => {
            if (e.target === els.modalOverlay) closeModal();
        });

        // ESC 关闭弹窗
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && els.modalOverlay.classList.contains('show')) {
                closeModal();
            }
        });
    }

    // ===== 书架数据加载 =====
    async function loadBookshelf() {
        if (!window.Auth || !window.Auth.isLoggedIn()) {
            state.shelfIds.clear();
            renderNovels();
            return;
        }
        try {
            const data = await window.Auth.api.getBookshelf();
            state.shelfIds = new Set(data.bookshelf.map(b => b.novelId));
        } catch (err) {
            state.shelfIds.clear();
        }
        renderNovels();
    }

    function enterShelfView() {
        if (!window.Auth || !window.Auth.isLoggedIn()) {
            showToast('请先登录后查看书架');
            window.Auth.openAuth('login');
            return;
        }
        state.shelfMode = true;
        state.keyword = '';
        els.searchInput.value = '';
        const shelfBtn = document.getElementById('myShelfBtn');
        if (shelfBtn) shelfBtn.classList.add('active');
        renderCategories();
        loadBookshelf().then(renderNovels);
    }

    // ===== 初始化 =====
    function init() {
        if (window.Auth && window.Auth.setToast) window.Auth.setToast(showToast);
        renderCategories();
        renderNovels();
        bindEvents();

        if (window.Auth && window.Auth.onChange) {
            window.Auth.onChange((user) => {
                if (user) {
                    loadBookshelf();
                } else {
                    state.shelfIds.clear();
                    state.shelfMode = false;
                    renderNovels();
                }
            });
        }

        document.addEventListener('shelf:view', enterShelfView);

        if (window.Auth && window.Auth.isLoggedIn()) {
            loadBookshelf();
        }
    }

    init();
})();