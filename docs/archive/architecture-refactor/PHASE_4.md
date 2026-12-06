# Phase 4 · 全量真实业务接入与 UI 迁移

[返回实施索引](ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](ARCHITECTURE_PLAN.md#phase-4) · [实施与验收边界](ARCHITECTURE_PLAN.md#implementation-rules)

沿用 Phase 2 的 API 覆盖清单和 Phase 3 的数据层，完成所有适用于移动端的业务。按 4A → 4B → 4C → 4D 顺序执行，可在新对话中指定单个批次。

## 开工前

每个批次从当前工作区和 Phase 2 的机器可读覆盖清单继续，先检查前一批次落地的共享实现。主要入口在 [概览](../../../lib/mobile_ui/overview)、[会话](../../../lib/mobile_ui/conversations)、[管理](../../../lib/mobile_ui/management) 和 [设置](../../../lib/mobile_ui/settings)。

## 本次实施

各批次对照固定上游的服务端返回和官方 WebUI 的类型与消费逻辑，补齐 `SuccessEnvelope.data` 等实际需要的业务响应类型、解析和映射。在 Phase 3 的共享模型基础上复用同一业务资源的模型，动态配置继续使用 Map 并保留未知字段。简单操作由 Repository 直接调用 SDK 并完成必要映射，按主方案第 7.1 节依据实际职责拆分共享逻辑。

<a id="phase-4a"></a>

### Phase 4A · 概览与系统状态

迁移运行状态、系统和进程资源、使用统计与适用诊断。按上游日志记录和日志服务已核对的 `time`、`level`、`data` 修复历史日志解析，复用 Phase 2 的 SSE 传输接入实时日志，实现查看、筛选和订阅生命周期。对应 [Issue #3](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/3) 和 [Issue #5](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) 的业务接入。

#### 4A 实施记录 · 2026-12-05

- 共享概览单独获取 `/api/v1/stats?sections=process,system`，显示主机 CPU、内存、AstrBot 数据目录所在磁盘的已用和总容量，以及进程 CPU、驻留内存和 Python 活跃线程数。沿用 Phase 3 的刷新时效和缓存，概览在前台打开时自动刷新，并分别显示主机及进程的采样时间。磁盘采样不可用时显示 `—`。消息和 Token 趋势共用图表及明细组件。 [统计服务](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/services/stat_service.py) · [官方概览](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/components/overview/OverviewSystemStats.vue)
- 概览、管理和设置可进入正式日志页。历史与实时使用同一解析和筛选逻辑，支持搜索、级别与时间范围、查看完整正文、暂停和恢复跟随。Live 只保留最近 500 条内存记录，使用时间、级别及正文去重。切到后台、切换标签或离开日志页时停止订阅，回到页面重新读取历史并用 `Last-Event-ID` 续接。补发范围受服务端内存缓存和协议限制。 [日志服务](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/services/log_service.py) · [官方日志页组件](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/components/shared/ConsoleDisplayer.vue)
- 日志页支持按时段导出服务端脱敏诊断 ZIP，借助 Android 和 iOS 的文件选择器保存。历史日志和 SSE 在确认 v1 路由缺失时尝试固定上游的 Legacy 路由。覆盖清单已记录 4A 的正式入口，以及归入 4D 的 Trace、Changelog、版本公告、网络源检测和存储维护。 [API 覆盖清单](../../architecture/api/coverage.json)
- 已对照固定版本源码做静态核对。Flutter 分析、自动化测试、构建、服务端联调和双端实际保存行为留待人工验收。

<a id="phase-4b"></a>

### Phase 4B · 会话与通信

迁移聊天、流式回复、停止生成、历史、会话分组、项目及工作区、文件和附件。接入上游支持且适用于移动端的实时多媒体、统一聊天及 IM 能力。处理分页、上传下载、消息状态及基本的去重和恢复。

#### 4B 实施记录 · 2026-12-05

- 原生 WebChat 通过 [会话 Repository](../../../lib/data/conversations/live_chat_repository.dart) 和 [聊天控制器](../../../lib/data/conversations/live_chat_controller.dart) 支持历史分页、流式回复、停止主会话生成、编辑后继续生成、重试和引用分支。发送结果未知时保留待确认内容，可核对服务器或放回输入框。已有生成从服务端 `active_runs` 和 `run_snapshot` 恢复，已结束的生成以历史记录为准。Demo 和 Live 共用消息列表、气泡和交互控件，Demo 样例与 Live 数据仍由各自的数据源提供。上游停止接口只接受主会话 ID，分支可停止本机接收。 [上游聊天服务](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/services/chat_service.py)
- 历史会话支持搜索、按平台筛选、分页、重命名、文本编辑、单项和批量删除、JSONL 导出。项目支持新建、修改工作区、归档会话及浏览和下载工作区文件。会话分组支持成员操作和会话覆盖规则。附件支持直接上传、分片上传与状态检查、取消、下载、图片预览、语音播放和音频文件转写。视频使用原生文件下载。实时通信页通过 Dashboard WebSocket 接入手动麦克风录音与语音回复、统一文本聊天，并可向已知平台会话发送经确认的消息。 [官方会话 API](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/api/v1.ts) · [实时语音服务](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/services/live_chat_service.py)
- [Drift v2](../../../drift_schemas/drift_schema_v2.json) 支持从 v1 加入加密会话页缓存，按实例和账户隔离。缓存覆盖最近会话列表及有界的聊天历史页，读取期为七天。密钥使用平台安全存储，快照按 AES-GCM 加密。退出时删除密钥和实例缓存，重连所需草稿与未确认消息保留在会话内存中。附件正文、文件访问令牌和实时语音不写入该缓存。
- [覆盖清单](../../architecture/api/coverage.json) 的 67 项 4B 规范操作中，60 项具有正式原生业务入口。5 项插件自定义 HTML 和脚本接口走官方 WebUI，一项为 Developer API Key 专用 WebSocket，一项为附件内容别名。源码和覆盖清单已静态核对，Drift 代码及 Schema 已生成。Flutter 分析、测试执行、构建、真实 AstrBot 联调和双端麦克风体验待人工验收。

<a id="phase-4c"></a>

### Phase 4C · 核心管理功能

迁移消息平台、机器人实例、模型及模型源、插件及市场、系统配置、配置档案、路由、命令和工具。完成上游支持的管理操作，统一动态表单及敏感字段处理。

#### 4C 实施记录 · 2026-12-06

- 管理与概览可进入原生平台、模型和插件页面。平台支持创建、编辑、启停、运行状态、删除及按需清理关联数据。飞书、Lark、微信、钉钉及 QQ 官方适配器的注册凭据在扫码后填入表单，确认保存后创建实例。模型支持源内发现、创建、编辑、启停、删除、测试及向量维度检测。源内模型沿用模型源的连接配置，删除模型源时提示关联模型会一并删除。 [核心管理 Repository](../../../lib/data/management/live_core_management_repository.dart)
- 插件管理支持 Git、ZIP 链接和本地 ZIP 安装，支持版本检查、启停、重载、更新、失败恢复、卸载、配置文件上传和更新来源绑定。插件市场支持选择及管理源。原生列表显示插件自定义页面，点击后在同一实例的官方 WebUI 中打开对应页面，脚本、桥接和插件自定义接口由 WebUI 处理。 [插件管理 Repository](../../../lib/data/management/live_plugin_management_repository.dart)
- 管理与设置可进入系统配置、配置档案和会话路由。原生表单按服务端元数据编辑常用字段，保留未修改字段及未知数据，凭据只显示设置状态，完整配置保存前重新读取并检查变更。配置档案支持创建、编辑、重命名和删除。路由支持单条及批量修改。命令支持启停、分组子命令、别名、冲突与权限管理。工具支持启停、权限设置及清理未注册工具的设置。账号凭据和 TOTP 管理归 4D。 [共享配置编辑器](../../../lib/mobile_ui/management/live_admin_widgets.dart)
- [API 覆盖清单](../../architecture/api/coverage.json) 记录了 126 项 4C 规范操作，其中 78 项有原生入口，38 项为别名，8 项由官方 WebUI 或其资源加载处理。剩余 2 项是固定上游的平台连通测试和市场分类占位接口。平台连通测试始终返回 `unsupported`，分类始终返回空数组。依赖已解析，对固定上游接口及原生调用点做了静态核对。Flutter 分析、自动化测试、构建、应用启动及实际服务器和设备联调均未执行。

<a id="phase-4d"></a>

### Phase 4D · 扩展管理与系统维护

迁移人格、Agent、知识库、MCP、Skills、计划任务、认证及 API Key 管理、适用权限、备份、恢复、更新、依赖管理、Trace、Changelog、T2I 和其余适用业务。汇总兼容别名、外部专用能力及动态插件网页的归属。

#### 4D 实施记录 · 2026-12-06

- 管理页接入人格及文件夹的维护、移动和排序，子代理配置及运行时，计划任务创建、编辑、启停与执行，MCP 服务、ModelScope 同步，以及文转图模板编辑和切换。动态表单复用 4C 的配置编辑器，MCP 请求头和环境变量使用遮盖输入。SDK 生成器从路径级 OpenAPI 参数补齐子代理详情、更新和删除所需的配置 ID。 [扩展管理 Repository](../../../lib/data/management/live_extension_repository.dart)
- 知识库支持编辑配置、查看索引统计、导入本地文档、链接或预切分 JSON、查询导入任务、浏览与删除文档和文本块、检索测试。Skills 支持 ZIP 导入与下载、启停、浏览和编辑文本文件，以及 Neo 候选评估、发布、同步和回滚。 [内容管理 Repository](../../../lib/data/management/live_content_repository.dart)
- 账号支持初始化、已有密码升级、修改账号、TOTP 启用及轮换、恢复码登录及更新。开发者 API Key 支持按权限和有效期创建、查看状态、吊销和删除，完整 Key 只在创建后展示。配置保存收到 TOTP 验证要求时保留本机登录。 [账号管理 Repository](../../../lib/data/management/live_account_repository.dart)
- 维护页接入备份创建、下载、上传、预检查和覆盖恢复。大备份按服务端分片大小上传，支持取消与分片状态检查。核心更新按用户选定版本创建任务，重启由独立入口触发。面板同步、Python 依赖安装、Trace 明细和筛选、存储清理、下载源连通性与测速、版本和公告也有实际操作入口。 [维护 Repository](../../../lib/data/management/live_maintenance_repository.dart)
- [API 覆盖清单](../../architecture/api/coverage.json) 记录 135 项 4D 操作，其中 118 项有原生调用、15 项为等效路径、2 项属于平台提供方的 Webhook。原生任务进度可按任务 ID 查询和手动刷新。已核对固定上游契约、生成 SDK 和原生调用，Flutter 分析、自动化测试、构建、应用启动与真实服务器联调留待人工执行。

## 交接

每个批次更新同一份覆盖清单，关联业务域、批次、Repository、UI 入口和有依据的验证状态。代码接入时按主方案第 5.2 节区分版本不支持、已确认的 Legacy 路径与实际接口缺失。四个批次全部完成、正式模式使用共享页面、所有适用业务有真实操作路径、过渡实现完成迁移后，Phase 4 才算完成。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
