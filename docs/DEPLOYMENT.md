# 本地部署说明

本说明针对当前课程项目源码结构整理，不包含个人服务器凭据或用户数据库。以下为开发环境部署方案，不是公网生产部署指南。当前精简版未重新编译或进行端到端测试。

## 1. AI Reader V2 与 Ollama

使用原始 AI Reader V2 项目（版本标识 0.87.0），不修改其源码。

```powershell
git clone --branch v0.87.0 https://github.com/mouseart2025/AI-Reader-V2.git
cd AI-Reader-V2/backend
uv sync --all-extras
```

另开终端启动可访问的 Ollama 服务。上游默认模型为 `qwen3:8b`，也可根据设备资源调整为已经安装的其他模型。远程 GPU 部署可通过 SSH 隧道转发远程 Ollama 的本地监听端口：

```powershell
ssh -N -L 127.0.0.1:11434:127.0.0.1:11434 -p SSH_PORT USER@SERVER
```

请将 SSH_PORT、USER 和 SERVER 替换为自己的配置；不要提交真实密码、私钥或令牌。远端需要已经运行 Ollama。不要将无鉴权的 Ollama 端口直接暴露至公网。

在 AI Reader backend 目录启动：

```powershell
$env:OLLAMA_BASE_URL = "http://127.0.0.1:11434"
$env:OLLAMA_MODEL = "qwen3:8b"
uv run uvicorn src.api.main:app --host 127.0.0.1 --port 8000
```

实际生效模型还可能受 AI Reader 持久化设置影响，以服务状态为准。详见[上游文档](https://github.com/mouseart2025/AI-Reader-V2)。

## 2. Node.js 业务后端

在悦读根目录打开 PowerShell：

```powershell
cd novel-website
npm ci
npm start
```

默认端口为 3000，首次启动会自动创建 `server/novel.db` 和数据表，但不会恢复原有账号或已导入小说。安装 better-sqlite3 可能需要与当前 Node.js 版本兼容的预编译依赖或本地构建工具。

AI Reader 与 Node.js 当前应在同一台主机运行：问答适配支持 `AI_READER_URL`，但知识库导入模块仍固定连接 `127.0.0.1:8000`。

## 3. 账号、管理员与小说

先通过手机客户端注册账号。保持在 `novel-website` 目录，可在另一个终端执行：

```powershell
node server/admin_access.js list
node server/admin_access.js grant USER_ID
```

将 `USER_ID` 替换为实际用户的数字 ID，授权后重新登录应用。管理员可以通过首页导入拥有合法使用权限的 TXT 小说，导入后可构建 AI 知识库。

如果自行准备了与原导入脚本兼容的古典小说 JSON 数据，也可以使用：

```powershell
node server/import_books.js "D:\path\to\public-books"
```

该路径下应有 `books` 子目录，其中包括 `hongloumeng`、`sanguoyanyi`、`shuihuzhuan`、`xiyouji` 的元数据 JSON、章节目录及正文文件。具体字段见 `server/import_books.js`。这不是任意 TXT 的批量导入命令。

## 4. 鸿蒙客户端

在 DevEco Studio 中打开悦读项目根目录，配置自己的 HarmonyOS SDK / 仓颉 SDK 和调试设备（原项目 build-profile 中目标 SDK 为 6.1.1(24)，cjpm 声明 cjc 1.1.3）。

修改 `entry/src/main/cangjie/novel_api.cj` 中 `NovelApi.baseHost` 与 `basePort`，使其指向模拟器或真机能够访问的 Node.js 服务地址；同步更新 `baseUrl`（标准格式如 `http://<host>:3000`）。原版代码保留了开发时的局域网地址，需要按实际网络调整。

使用 DevEco Studio 编译并运行 entry 模块。签名和本地 SDK 配置由开发者在自己的环境中生成，不能共享私钥。

## 5. 开发环境安全提示

当前源码的 Express 静态托管范围为整个业务项目目录，可能暴露 SQLite 或其他本地文件；HTTP 与会话机制也未按公网生产要求加固。在进一步限制静态资源目录、启用 HTTPS 并完成安全测试前，仅在可信开发网络内使用，不直接对公网开放。

不提交本地数据库、模型权重、真实账号、个人配置、签名证书或 SSH 密钥。公开截图及视频前，确认不含敏感信息和受 SDK 体验协议限制的内容。
