# 阅卷小说 - 在线小说阅读网（含用户登录、评论与书架）

一个简洁美观的小说阅读网站，支持**多用户注册登录**、**小说评论**与**个人书架**，数据存入本地 SQLite 数据库。

## 功能特性

### 原有功能
- **六大分类**：玄幻、武侠、现实、军事、历史、游戏，点击导航一键筛选
- **搜索查询**：支持按 **书名** 或 **作者** 两种方式搜索
- **智能排序**：综合排序、字数从多到少、字数从少到多、按书名排序
- **详情弹窗**：点击卡片查看内容简介
- **CSS 渐变封面**：无需图片资源
- **响应式布局**：适配桌面、平板、手机
- **内置 30 部小说**

### 新增功能
- **用户注册 / 登录 / 退出**：支持多用户，密码经 bcrypt 哈希后存储，安全可靠
- **会话保持**：登录后 token 存 localStorage，7 天有效
- **小说评论**：在每本小说详情弹窗中可发表、查看、删除自己的评论
- **评论持久化**：所有评论存入 SQLite 数据库，跨用户共享
- **个人书架**：登录后可将小说加入/移出书架，书架数据持久化到 SQLite
- **书架视图**：点击右上角「我的书架」只看自己收藏的小说，已收藏卡片带星标
- **登录态联动**：未登录时点击评论框或书架按钮自动弹出登录窗口

## 技术栈

| 层 | 技术 |
|---|---|
| 前端 | 原生 HTML / CSS / JavaScript（无框架） |
| 后端 | Node.js + Express |
| 数据库 | better-sqlite3（SQLite） |
| 密码加密 | bcryptjs |

## 目录结构

```
novel-website/
├── index.html            # 主页面
├── css/
│   └── style.css         # 样式（含登录弹窗、评论区样式）
├── js/
│   ├── data.js           # 小说数据（30部作品）
│   ├── auth.js           # 登录/注册/评论 API 封装与 UI
│   └── app.js            # 业务逻辑（含评论区集成）
├── server/
│   ├── server.js         # Express 服务器（API + 静态托管）
│   ├── db.js             # SQLite 数据库初始化
│   └── novel.db          # 数据库文件（首次运行自动生成）
├── package.json
└── README.md
```

## 快速开始

### 1. 安装依赖

```bash
cd novel-website
npm install
```

### 2. 启动服务

```bash
npm start
```

启动后会看到：

```
  阅卷小说服务已启动
  访问地址: http://localhost:3000
  数据库:   .../server/novel.db
```

### 3. 浏览器访问

打开 `http://localhost:3000` 即可使用。

## 使用说明

### 用户登录 / 注册
1. 点击页面右上角「登录」或「注册」按钮
2. 注册需输入用户名（2-20 字符）和密码（至少 6 字符）
3. 登录后右上角显示用户名与「退出」按钮
4. 登录态在本地保留 7 天

### 发表评论
1. 点击任意小说卡片打开详情弹窗
2. 滚动到底部「读者评论」区域
3. 在输入框输入评论（最多 500 字），点击「发表评论」
4. 未登录时点击输入框会自动弹出登录窗口
5. 自己的评论可点击「删除」移除

### 管理书架
1. 登录后，在任意小说详情弹窗点击「加入书架」即可收藏
2. 已收藏的小说按钮变为「✓ 已在书架」，再次点击即移出
3. 已收藏小说卡片右上角显示金色星标
4. 点击右上角「我的书架」按钮，进入书架视图，只显示自己收藏的小说
5. 在书架视图内移出小说会实时从列表消失；点击分类导航或搜索可退出书架视图

## API 一览

| 方法 | 路径 | 说明 | 鉴权 |
|---|---|---|---|
| POST | `/api/register` | 注册 | 否 |
| POST | `/api/login` | 登录 | 否 |
| GET  | `/api/me` | 获取当前用户 | 是 |
| POST | `/api/logout` | 退出 | 否 |
| GET  | `/api/novels/:id/comments` | 获取小说评论 | 否 |
| POST | `/api/novels/:id/comments` | 发表评论 | 是 |
| DELETE | `/api/comments/:id` | 删除评论（仅本人） | 是 |
| GET  | `/api/bookshelf` | 获取我的书架 | 是 |
| POST | `/api/bookshelf/:novelId` | 加入书架 | 是 |
| DELETE | `/api/bookshelf/:novelId` | 移出书架 | 是 |

## 数据库表结构

```sql
-- 用户表
CREATE TABLE users (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  username      TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  created_at    TEXT NOT NULL DEFAULT (datetime('now','localtime'))
);

-- 评论表
CREATE TABLE comments (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  novel_id   INTEGER NOT NULL,
  user_id    INTEGER NOT NULL,
  username   TEXT NOT NULL,
  content    TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  FOREIGN KEY (user_id) REFERENCES users(id)
);

-- 书架表
CREATE TABLE bookshelf (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id    INTEGER NOT NULL,
  novel_id   INTEGER NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  UNIQUE (user_id, novel_id),
  FOREIGN KEY (user_id) REFERENCES users(id)
);
```

## 技术说明

- 后端用 `better-sqlite3` 同步操作 SQLite，首次启动自动建表
- 密码使用 `bcryptjs` 哈希存储，不存明文
- 登录态用随机 token 维护在服务端内存，前端存 localStorage
- 前端通过 `fetch` 调用 API，评论实时加载与刷新
- 前端保持原有纯静态风格，仅新增 `auth.js` 模块化管理登录与评论
