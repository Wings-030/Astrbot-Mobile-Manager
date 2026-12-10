# UI/UX V2 · 功能迁移清单

基线 `3268c15` 的导航顺序为「概览、会话、管理、设置」。下表记录 V2 入口及复用页面，也用于 Phase 7 回归。一级页面变更见 [Phase 2](phases/PHASE_2.md#验收与交付)，概览自定义及插件收藏见 [Phase 5](phases/PHASE_5.md#验收与交付)。

Live 路由默认保留认证、连接状态、权限及版本判断。Demo 对照 `MobilePreviewApp`、`DemoStore` 及同类页面核对入口和状态。样例数据只代表演示场景。

## 概览

| 旧入口 | V2 入口 | 复用目标及保留能力 |
| --- | --- | --- |
| 概览首屏 → 实例、运行状态、连接 | 概览 → 运行状态／连接状态 | `LiveOverviewPage`、`OverviewPage`、`ConnectionStatus`。服务器、运行时长、服务状态、重连、快照及过期提示。 |
| 概览 → 资源监控 | 概览首屏显示主机摘要；概览 → 运行数据 → 资源监控 | 保留主机 CPU、内存、数据盘，及 AstrBot 进程 CPU、驻留内存、Python 活跃线程与各自观测时间。 |
| 概览 → 活动，管理 → 运行记录 → 统计 | 概览 → 活动卡片；概览 → 运行数据 → 活动统计 | `ActivityMetric`、`LiveActivityTrendPage`、Demo `ActivityTrendPage`。保留消息、Token、活跃会话等已有指标和明细。 |
| 概览／管理 → 服务汇总 | 概览 → 服务状态 → 平台、模型、已启用插件 | 复用 `ServiceCategory`、`LiveResource.service()`、`openLiveResource()`，保留状态摘要和对应管理入口，Demo 使用 `ServiceListPage`。 |
| 概览 → 日志与诊断，管理 → 运行记录 → 日志，设置 → 日志与诊断 | 概览 → 运行日志；Live 更多 → 系统维护 → 日志与诊断；Demo 更多 → 系统维护 → 诊断 → 查看与导出日志 | `openLiveLogs()` 和 `openManagedLogs()` 共用[连续控制台](phases/PHASE_3.md)。Live 按时段导出服务端脱敏 ZIP，Demo 导出筛选后的样例文本。 |
| 管理 → 运行记录 → Trace | 概览 → 运行数据 → Trace | `openLiveResource(LiveResource.traces)` → `openLiveMaintenance(MaintenanceArea.traces)`；Demo 使用 `openManagedTraces()`。继续提供各自的记录及采集设置。 |
| 概览 → 刷新概览 | 概览 → 下拉刷新 | `LiveOverviewPage` 原刷新及自动更新，保留断线时查看连接状态、重试和缓存反馈。 |
| 管理 → 配置档案内的模型字段 | 概览 → 配置档案／对话模型／回退模型 | 概览可选档案并打开 [Phase 4 快捷模型页](phases/PHASE_4.md)。「管理配置档案」通往完整的档案列表和编辑器。 |
| 管理 → 插件页面 | 概览 → 常用插件；扩展 → 插件页面 | 概览按工作台收藏顺序展示快捷入口。「编辑」可调整常用插件、运行日志等模块，运行状态固定显示。 |

## 配置

| 旧入口 | V2 入口 | 复用目标及保留能力 |
| --- | --- | --- |
| 管理 → 配置与任务 → 配置档案（Demo 为配置文件） | 配置 → 配置档案 | `CoreAdmin.profiles` 保留新建、编辑、改名、删除。动态编辑器显示配置分组、翻译及条件字段，Live 档案详情提供快捷模型切换。 |
| 管理 → 服务 → 模型提供商 | 配置 → 模型提供商 → 模型／模型源 | `CoreAdmin.providers`，包括子级模型源管理。保留增删改、发现模型、测试及 Embedding 维度检测。 |
| 管理 → 服务 → 消息平台 | 配置 → 消息平台 | `CoreAdmin.bots`。平台实例编辑、注册、启停、状态、清理及现有版本支持的测试行为。 |
| 管理 → 配置与任务 → 人格／子代理 | 配置 → 接入与智能体 → 人格／子代理 | `openLiveExtensions(ExtensionAdmin.personas/agents)`。保留人格文件夹、新建、移动、排序、编辑和删除，以及子代理与运行时查询。 |
| 管理 → 配置与任务 → 会话路由 | 配置 → 高级配置 → 会话路由 | `CoreAdmin.routes`。保留配置映射及当前版本支持的会话覆盖和路由规则。 |
| 管理 → 系统配置；设置 → 系统设置 → 管理系统配置 | 配置 → 高级配置 → 系统配置 | `CoreAdmin.system`、`LiveCoreManagementRepository` 与现有动态表单。更多仍可保留系统运行信息及前往同一编辑页的入口。 |

Live 的基础分派在 [`live_management_page.dart`](../../../lib/mobile_ui/management/live_management_page.dart) 和 [`live_core_management_page.dart`](../../../lib/mobile_ui/management/live_core_management_page.dart)，Demo 对应 [`management_page.dart`](../../../lib/mobile_ui/management/management_page.dart)、`ManagedKind` 和 `ServiceListPage`。

## 扩展

| 旧入口 | V2 入口 | 复用目标及保留能力 |
| --- | --- | --- |
| 管理 → 扩展 → 插件页面（原 Demo 为插件视图），插件详情 → 可用页面 | 扩展 → 插件页面 → 插件工作台；插件详情 → 插件页面 | 工作台通过 `installed()` 和 `pages(pluginId)` 发现页面，支持搜索、收藏、置顶和排序。工作台、概览和已安装详情复用 `onOpenPluginView(pluginId, view)`。 |
| 管理 → 服务 → 已安装插件 | 扩展 → 插件 → 已安装／加载失败 | `PluginAdmin.installed`。保留启停、安装、更新、重载、卸载、失败修复、说明和变更日志、设置、日志级别及插件配置模板或文件。 |
| 管理 → 扩展 → 插件市场 | 扩展 → 插件 → 插件市场 → 插件源 | `PluginAdmin.market` 及现有插件源和安装流程。保留搜索、源配置、功能支持时的分类，以及市场、Git、URL 或 ZIP 安装方式。 |
| 管理 → 扩展 → MCP | 扩展 → AI 扩展 → MCP | `openLiveExtensions(ExtensionAdmin.mcp)`，保留服务管理、测试和同步。 |
| 管理 → 扩展 → Skills | 扩展 → AI 扩展 → Skills／Neo | `openLiveContent(skills: true)`，保留文件编辑、导入导出、批量操作及 Neo 候选、评估、发布和回滚。 |
| 管理 → 扩展 → 命令／工具 | 扩展 → AI 扩展 → 命令／工具 | `CoreAdmin.commands/tools`，保留启停、权限、别名及命令冲突处理。 |
| 管理 → 配置与任务 → 知识库 | 扩展 → 知识与自动化 → 知识库 | `openLiveContent(skills: false)`，保留库设置、文档、导入、文本块及检索。旧插件知识库仍使用动态插件入口。 |
| 管理 → 配置与任务 → 计划任务／文转图 | 扩展 → 知识与自动化 → 计划任务／文转图 | `openLiveExtensions(ExtensionAdmin.jobs/templates)`，保留计划任务启停及运行，文转图模板预览、编辑、启用和恢复默认。 |

插件入口见 [`live_plugin_management_page.dart`](../../../lib/mobile_ui/management/live_plugin_management_page.dart) 和 [`app.dart`](../../../lib/app.dart)。保留现有 SSH WebView 与允许时的直连外部浏览器以及旧接口回退逻辑。扩展与内容继续使用 [`live_extension_page.dart`](../../../lib/mobile_ui/management/live_extension_page.dart)、[`live_content_page.dart`](../../../lib/mobile_ui/management/live_content_page.dart)。Demo 保留已有插件视图、市场及资源样例。

## 更多

| 旧入口 | V2 入口 | 复用目标及保留能力 |
| --- | --- | --- |
| 会话 → 最近／新建 → 聊天 | 更多 → 会话 → 会话与聊天 → 最近／新建 | `LiveConversationsPage` → `LiveChatPage`；Demo `ConversationsPage` → `ChatPage`。保留草稿、附件、发送、续接、消息操作、工具反馈及现有媒体和卡片交互。导航栏进入编辑，底栏管理已选会话。普通模式可左滑或长按菜单删除，列表可下拉刷新。 |
| 会话 → 项目／工作区／历史会话 | 更多 → 会话 → 项目与工作区／历史会话 | `openLiveProjects()`、`openLiveWorkspace()`、`openLiveHistoryList()`；Demo 复用项目和历史页。会话列表内的原快捷入口继续可用。Live 历史会话在同一筛选范围内保留跨页选择，底栏保留导出。 |
| 会话 → 会话分组／实时通信 | 更多 → 会话 → 分组／平台消息与实时通信 | `openLiveConversationGroups()`、`openLiveCommunication()`。保留分组管理、平台消息与连接状态。 |
| 概览 → 打开设置，设置 → 服务器 | 概览右上角切到更多；更多 → 服务器与账号 → 服务器 | Live 复用 `onOpenServer`，保留服务器列表、详情、添加与编辑、切换、重连。Demo 使用「服务器连接」。概览快捷按钮保留更多当前返回栈。 |
| 设置 → 账号 → 双因素认证／开发者 API Key | 更多 → 服务器与账号 → 账号相关页面 | `openLiveAccount()`。保留账号资料与登录状态、退出、TOTP 与恢复码、API Key 签发、权限、吊销及删除。 |
| 设置 → 系统设置 | 更多 → 系统维护 → 系统运行信息 | 保留现有运行信息及前往 `CoreAdmin.system` 的可用入口。 |
| 设置 → 备份与恢复 | 更多 → 系统维护 → 备份与恢复 | `MaintenanceArea.backups`，保留创建、下载、重命名、上传、任务进度、预检查、恢复与删除。 |
| 设置 → 更新与依赖 | 更多 → 系统维护 → 更新、依赖与重启 | `MaintenanceArea.updates`，保留核心与面板更新、进度、Python 依赖和核心重启；现有升级恢复及重连流程继续可用。 |
| 设置 → 服务器存储／下载源诊断／版本与公告 | 更多 → 系统维护 → 存储／下载源诊断／版本与公告 | `MaintenanceArea.storage/network/changelog`，保留清理、代理及镜像检测、公告及更新日志详情。 |
| 设置 → 外观与交互／材质对照／关于 | 更多 → 应用设置 → 外观／减少透明度／材质对照／关于 | `SettingsIndex` 和 `MaterialPreviewPage`，保留系统、浅深色、玻璃样式及减少透明度。 |
| 设置 → 离线样例／重置离线样例 | 更多 → 离线样例 | `PreviewSettingsPage`，保留正常、空、部分服务异常、断线及重置流程。 |
| 管理、会话、设置或未登录概览 → 打开 WebUI | 更多 → 打开官方 WebUI；认证和插件等场景保留必要跳转 | 复用 `onOpenWebUi` 及 `app.dart` 的打开逻辑。遵循 `canOpenWebUi`、认证和连接条件。 |

复用 [`live_conversations_page.dart`](../../../lib/mobile_ui/conversations/live_conversations_page.dart)、[`live_chat_records.dart`](../../../lib/mobile_ui/conversations/live_chat_records.dart)、[`live_settings_page.dart`](../../../lib/mobile_ui/settings/live_settings_page.dart) 与 [`live_maintenance_page.dart`](../../../lib/mobile_ui/settings/live_maintenance_page.dart) 的现有页面。

会话分组、实时通信和官方 WebUI 走 Live。Demo 提供本地会话、项目、工作区、历史、插件视图和服务器及账号样例。

## 标签外的流程

| 旧入口 | V2 入口 | 复用目标及保留能力 |
| --- | --- | --- |
| 首次启动／新增／编辑服务器、连接状态 | 首次连接仍走独立流程，新增和编辑从服务器入口打开 | `app.dart`、`ConnectionScreen`、`ConnectionStatus` 和设置服务器列表及详情。三个入口共用分组表单。SSH 端口、SSH 转发目标及 HTTPS 自定义证书指纹可在「高级设置」编辑。 |
| 未连接、登录、初始化、升级密码、恢复或验证 | 继续使用相应的连接、认证及恢复流程 | `LiveOverviewPage`、`DashboardSignInPrompt`、会话及连接控制器。保留 SSH 指纹确认、TLS 证书验证、凭据安全存储及登录／退出后的导航。 |
| 聊天消息卡片、工作台与链接触发的插件入口 | 相同上下文进入插件页面；通用入口在扩展工作台 | 核对现有客户端回调、桥接和旧 WebUI 回退；按当前上游契约验证动态页面与实际权限。 |

旧 Figma 二级画板用来复核页面和状态，历史覆盖文档用来查找更细的操作、路由别名和动态入口。实施时以实际可用业务与版本为准。 [旧 Figma 迁移索引](https://www.figma.com/design/qZK6FZtDojk51mSODDiOwj/Astrbot-Mobie?node-id=15-10497) · [旧 UI 覆盖表](../MOBILE_UI_COVERAGE.md) · [API 契约与覆盖](../../architecture/api/) · [架构回归记录](../architecture-refactor/PHASE_7.md)
