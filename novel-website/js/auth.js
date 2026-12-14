window.Auth = (function () {
    'use strict';

    const TOKEN_KEY = 'novel_token';
    const USER_KEY = 'novel_user';

    function getToken() { return localStorage.getItem(TOKEN_KEY); }
    function getLocalUser() {
        try { return JSON.parse(localStorage.getItem(USER_KEY) || 'null'); } catch (e) { return null; }
    }
    function setSession(token, user) {
        localStorage.setItem(TOKEN_KEY, token);
        localStorage.setItem(USER_KEY, JSON.stringify(user));
    }
    function clearSession() {
        localStorage.removeItem(TOKEN_KEY);
        localStorage.removeItem(USER_KEY);
    }

    async function request(url, options = {}) {
        const headers = Object.assign({}, options.headers || {});
        const token = getToken();
        if (token) headers['Authorization'] = 'Bearer ' + token;
        if (options.body && typeof options.body === 'object') {
            headers['Content-Type'] = 'application/json';
            options.body = JSON.stringify(options.body);
        }
        const res = await fetch(url, { method: options.method || 'GET', headers, body: options.body });
        let data;
        try { data = await res.json(); } catch (e) { data = {}; }
        if (!res.ok) throw new Error(data.error || ('请求失败 (' + res.status + ')'));
        return data;
    }

    const api = {
        register: (username, password) => request('/api/register', { method: 'POST', body: { username, password } }),
        login: (username, password) => request('/api/login', { method: 'POST', body: { username, password } }),
        logout: () => request('/api/logout', { method: 'POST' }),
        me: () => request('/api/me'),
        getComments: (novelId) => request('/api/novels/' + novelId + '/comments'),
        addComment: (novelId, content) => request('/api/novels/' + novelId + '/comments', { method: 'POST', body: { content } }),
        deleteComment: (cid) => request('/api/comments/' + cid, { method: 'DELETE' }),
        getBookshelf: () => request('/api/bookshelf'),
        addBookshelf: (novelId) => request('/api/bookshelf/' + novelId, { method: 'POST' }),
        removeBookshelf: (novelId) => request('/api/bookshelf/' + novelId, { method: 'DELETE' })
    };

    const state = { user: getLocalUser(), authMode: 'login' };

    const els = {
        userArea: document.getElementById('userArea'),
        authOverlay: document.getElementById('authOverlay'),
        authClose: document.getElementById('authClose'),
        authForm: document.getElementById('authForm'),
        authUsername: document.getElementById('authUsername'),
        authPassword: document.getElementById('authPassword'),
        authSubmit: document.getElementById('authSubmit'),
        authHint: document.getElementById('authHint')
    };

    let toastFn = null;
    function setToast(fn) { toastFn = fn; }
    function toast(msg) { if (toastFn) toastFn(msg); }

    function renderUserArea() {
        if (state.user) {
            els.userArea.innerHTML = `
                <button class="user-btn user-shelf" id="myShelfBtn">我的书架</button>
                <span class="user-greeting">你好，<strong>${escapeHtml(state.user.username)}</strong></span>
                <button class="user-btn user-logout" id="logoutBtn">退出</button>
            `;
            const logoutBtn = document.getElementById('logoutBtn');
            if (logoutBtn) logoutBtn.addEventListener('click', handleLogout);
            const shelfBtn = document.getElementById('myShelfBtn');
            if (shelfBtn) shelfBtn.addEventListener('click', () => {
                document.dispatchEvent(new CustomEvent('shelf:view'));
            });
        } else {
            els.userArea.innerHTML = `
                <button class="user-btn user-login" data-mode="login">登录</button>
                <button class="user-btn user-register" data-mode="register">注册</button>
            `;
            els.userArea.querySelectorAll('[data-mode]').forEach(btn => {
                btn.addEventListener('click', () => openAuth(btn.dataset.mode));
            });
        }
        document.dispatchEvent(new CustomEvent('auth:change', { detail: { user: state.user } }));
    }

    function openAuth(mode) {
        state.authMode = mode || 'login';
        document.querySelectorAll('.auth-tab').forEach(t => {
            t.classList.toggle('active', t.dataset.mode === state.authMode);
        });
        els.authSubmit.textContent = state.authMode === 'login' ? '登录' : '注册';
        els.authHint.textContent = '';
        els.authForm.reset();
        els.authOverlay.classList.add('show');
        setTimeout(() => els.authUsername.focus(), 100);
    }

    function closeAuth() {
        els.authOverlay.classList.remove('show');
    }

    async function handleSubmit(e) {
        e.preventDefault();
        const username = els.authUsername.value.trim();
        const password = els.authPassword.value;
        els.authSubmit.disabled = true;
        els.authHint.textContent = '';
        try {
            const fn = state.authMode === 'login' ? api.login : api.register;
            const data = await fn(username, password);
            setSession(data.token, data.user);
            state.user = data.user;
            renderUserArea();
            closeAuth();
            toast(state.authMode === 'login' ? `欢迎回来，${data.user.username}` : `注册成功，欢迎加入，${data.user.username}`);
        } catch (err) {
            els.authHint.textContent = err.message;
        } finally {
            els.authSubmit.disabled = false;
        }
    }

    async function handleLogout() {
        try { await api.logout(); } catch (e) { /* ignore */ }
        clearSession();
        state.user = null;
        renderUserArea();
        toast('已退出登录');
    }

    function bindEvents() {
        document.querySelectorAll('.auth-tab').forEach(tab => {
            tab.addEventListener('click', () => {
                state.authMode = tab.dataset.mode;
                document.querySelectorAll('.auth-tab').forEach(t => t.classList.toggle('active', t === tab));
                els.authSubmit.textContent = state.authMode === 'login' ? '登录' : '注册';
                els.authHint.textContent = '';
            });
        });
        els.authForm.addEventListener('submit', handleSubmit);
        els.authClose.addEventListener('click', closeAuth);
        els.authOverlay.addEventListener('click', (e) => { if (e.target === els.authOverlay) closeAuth(); });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && els.authOverlay.classList.contains('show')) closeAuth();
        });
    }

    function escapeHtml(str) {
        const div = document.createElement('div');
        div.textContent = String(str);
        return div.innerHTML;
    }

    function init() {
        renderUserArea();
        bindEvents();
    }

    init();

    return {
        api,
        setToast,
        getUser: () => state.user,
        isLoggedIn: () => !!state.user,
        openAuth,
        onChange: (cb) => document.addEventListener('auth:change', (e) => cb(e.detail.user))
    };
})();