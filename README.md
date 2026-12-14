# 悦读 · YueDu

面向长篇小说阅读的 HarmonyOS 原生应用，将移动端阅读、个人书架、章节缓存与可追溯 AI 问答整合到同一阅读流程中。

> 本仓库包含悦读的鸿蒙客户端与 Node.js 业务后端。AI 知识构建及问答引擎采用独立开源项目 [AI Reader V2](https://github.com/mouseart2025/AI-Reader-V2)，本项目负责移动端接入和业务集成。

## 应用截图

以下为鸿蒙模拟器中的实际运行界面。

| 小说首页 | 正文阅读 | 阅读设置 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/home.png" width="220" alt="小说首页"> | <img src="docs/screenshots/reader.png" width="220" alt="正文阅读"> | <img src="docs/screenshots/reading-settings.png" width="220" alt="阅读设置"> |

### AI 阅读助手与原文溯源

| AI 小说问答 | 回答来源章节 | 来源原文与阅读器跳转 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/ai-chat.png" width="220" alt="AI 小说问答"> | <img src="docs/screenshots/ai-sources.png" width="220" alt="回答来源章节"> | <img src="docs/screenshots/source-text.png" width="220" alt="来源原文与阅读器跳转"> |

## 功能

- 小说浏览、搜索、分类筛选、详情与章节目录。
- 正文阅读、字号与行距调节、阅读位置本地保存和恢复。
- 用户注册、登录、密码修改、书架收藏及书友评论。
- 管理员 TXT 导入、导入作品管理和 AI 知识库构建。
- 本地磁盘缓存、LRU 淘汰、下一章异步预加载及已缓存章节的离线读取。
- AI 小说问答、流式回答、连续对话、知识库状态展示和来源章节查看；当来源标题可唯一匹配时，支持跳转至本地阅读器。

## 系统架构

```mermaid
flowchart TD
    A["HarmonyOS 原生客户端<br/>仓颉 / ArkUI"] -->|"HTTP / 流式响应"| B["Node.js / Express 业务后端"]
    A --> C["设备本地缓存<br/>LRU / 阅读进度 / 设置"]
    B --> D[("SQLite<br/>用户 / 小说 / 章节 / 书架")]
    B -->|"HTTP / WebSocket"| E["AI Reader V2<br/>FastAPI"]
    E --> F["小说知识库<br/>章节事实 / 实体 / 检索索引"]
    E --> G["Ollama / LLM 服务"]
```

课程演示使用远程 GPU 服务器运行 Ollama，通过 SSH 本地端口转发向 AI Reader 提供模型服务；也可以按照 AI Reader 的文档配置本机模型。移动端不直接运行大语言模型。

## 实现要点

| 模块 | 实现 |
| --- | --- |
| 移动端 | 仓颉、ArkUI，原生阅读器与 AI 对话界面 |
| 业务服务 | Express、SQLite、bcryptjs、Bearer Token、管理员权限 |
| 缓存 | 元数据与正文分开缓存，容量分别为 8 / 20 条；LRU、互斥锁、异步预加载 |
| AI 集成 | 小说 ID 映射、导入与构建状态管理、会话管理、WebSocket 到 NDJSON 流式转发 |
| 来源定位 | AI 来源原文查看、规范化章节标题唯一匹配、本地章节跳转 |

### AI 技术路线及贡献边界

AI Reader V2 负责章节解析、全书实体预扫描、逐章结构化事实提取（ChapterFact）、知识整合和基于知识库的检索增强问答。其 RAG 路径可以利用结构化人物档案、事件、向量检索和原文检索等信息；具体检索路径与模型取决于部署配置。

悦读的主要开发工作是原生阅读客户端、账号和小说业务系统、阅读缓存与预加载、AI 服务协议适配及原文章节匹配。不将 AI Reader 原有算法、可选 Agent 功能或上游知识库能力声明为悦读原创成果。

## 目录

```text
YueDu/
├── AppScope/             # 应用级配置及图标
├── entry/                # 仓颉客户端、资源、测试与构建配置
├── hvigor/               # 构建工具配置
├── novel-website/        # Express 业务后端及早期 Web 前端
│   ├── server/           # 业务 API、SQLite、AI Reader 适配
│   ├── package.json
│   └── package-lock.json
├── docs/                 # 本地部署说明
├── README.md
├── THIRD_PARTY_NOTICES.md
└── .gitignore
```

## 本地运行

需要具备仓颉开发能力的 DevEco Studio / HarmonyOS SDK、Node.js（原开发环境为 v24）、Python 3.11+、uv，以及可访问的模型服务。

详细步骤见 [部署说明](docs/DEPLOYMENT.md)，包括：
启动 AI Reader 和 Ollama、安装 Node.js 依赖、初始化小说数据、配置客户端连接地址及管理员权限。

本仓库不附带 SDK、模型权重、虚拟环境、用户数据库或未核实授权的全量小说数据。

## 后续计划

- 建立小说问答评测集，分析原版检索与回答失败案例。
- 研究自适应检索、跨章节证据整合及回答事实验证。
- 完善配置、测试、安全性和部署体验。

上述内容为后续计划，并非已经实现的功能。

## 开源依赖与致谢

感谢 [mouseart2025/AI-Reader-V2](https://github.com/mouseart2025/AI-Reader-V2) 及其贡献者。当前集成所依据的上游源码版本标识为 0.87.0，上游采用 GNU AGPL-3.0。请保留其许可证及版权声明，并遵守第三方数据与依赖各自的授权条款。

本仓库的原创代码授权以项目维护者正式添加的 LICENSE 为准；上游许可证不会因本仓库的授权选择而改变。详见 [第三方来源说明](THIRD_PARTY_NOTICES.md)。
