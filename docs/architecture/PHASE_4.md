# Phase 4 · 全量真实业务接入与 UI 迁移

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-4) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

沿用 Phase 2 的 API 覆盖清单和 Phase 3 的数据层，完成所有适用于移动端的业务。按 4A → 4B → 4C → 4D 顺序执行，可在新对话中指定单个批次。

## 开工前

每个批次从当前工作区和 Phase 2 的机器可读覆盖清单继续，先检查前一批次落地的共享实现。主要入口在 [概览](../../lib/mobile_ui/overview)、[会话](../../lib/mobile_ui/conversations)、[管理](../../lib/mobile_ui/management) 和 [设置](../../lib/mobile_ui/settings)。

## 本次实施

各批次对照固定上游的服务端返回和官方 WebUI 的类型与消费逻辑，补齐 `SuccessEnvelope.data` 等实际需要的业务响应类型、解析和映射。在 Phase 3 的共享模型基础上复用同一业务资源的模型，动态配置继续使用 Map 并保留未知字段。简单操作由 Repository 直接调用 SDK 并完成必要映射，按主方案第 7.1 节依据实际职责拆分共享逻辑。

<a id="phase-4a"></a>

### Phase 4A · 概览与系统状态

迁移运行状态、系统和进程资源、使用统计与适用诊断。按上游日志记录和日志服务已核对的 `time`、`level`、`data` 修复历史日志解析，复用 Phase 2 的 SSE 传输接入实时日志，实现查看、筛选和订阅生命周期。对应 [Issue #3](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/3) 和 [Issue #5](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) 的业务接入。

#### 4A 实施记录 · 2026-12-05

- 共享概览单独获取 `/api/v1/stats?sections=process,system`，显示主机 CPU、内存、AstrBot 数据目录所在磁盘的已用和总容量，以及进程 CPU、驻留内存和 Python 活跃线程数。沿用 Phase 3 的刷新时效和缓存，概览在前台打开时自动刷新，并分别显示主机及进程的采样时间。磁盘采样不可用时显示 `—`。消息和 Token 趋势共用图表及明细组件。 [统计服务](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/services/stat_service.py) · [官方概览](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/components/overview/OverviewSystemStats.vue)
- 概览、管理和设置可进入正式日志页。历史与实时使用同一解析和筛选逻辑，支持搜索、级别与时间范围、查看完整正文、暂停和恢复跟随。Live 只保留最近 500 条内存记录，使用时间、级别及正文去重。切到后台、切换标签或离开日志页时停止订阅，回到页面重新读取历史并用 `Last-Event-ID` 续接。补发范围受服务端内存缓存和协议限制。 [日志服务](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/services/log_service.py) · [官方日志页组件](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/components/shared/ConsoleDisplayer.vue)
- 日志页支持按时段导出服务端脱敏诊断 ZIP，借助 Android 和 iOS 的文件选择器保存。历史日志和 SSE 在确认 v1 路由缺失时尝试固定上游的 Legacy 路由。覆盖清单已记录 4A 的正式入口，以及归入 4D 的 Trace、Changelog、版本公告、网络源检测和存储维护。 [API 覆盖清单](api/coverage.json)
- 已对照固定版本源码做静态核对。Flutter 分析、自动化测试、构建、服务端联调和双端实际保存行为留待人工验收。

<a id="phase-4b"></a>

### Phase 4B · 会话与通信

迁移聊天、流式回复、停止生成、历史、会话分组、项目及工作区、文件和附件。接入上游支持且适用于移动端的实时多媒体、统一聊天及 IM 能力。处理分页、上传下载、消息状态及基本的去重和恢复。

<a id="phase-4c"></a>

### Phase 4C · 核心管理功能

迁移消息平台、机器人实例、模型及模型源、插件及市场、系统配置、配置档案、路由、命令和工具。完成上游支持的管理操作，统一动态表单及敏感字段处理。

<a id="phase-4d"></a>

### Phase 4D · 扩展管理与系统维护

迁移人格、Agent、知识库、MCP、Skills、计划任务、认证及 API Key 管理、适用权限、备份、恢复、更新、依赖管理、Trace、Changelog、T2I 和其余适用业务。汇总兼容别名、外部专用能力及动态插件网页的归属。

## 交接

每个批次更新同一份覆盖清单，关联业务域、批次、Repository、UI 入口和有依据的验证状态。代码接入时按主方案第 5.2 节区分版本不支持、已确认的 Legacy 路径与实际接口缺失。四个批次全部完成、正式模式使用共享页面、所有适用业务有真实操作路径、过渡实现完成迁移后，Phase 4 才算完成。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
