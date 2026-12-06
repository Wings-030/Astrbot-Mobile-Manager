# Phase 3 · 本地数据库、Repository 与同步基础

[返回实施索引](ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](ARCHITECTURE_PLAN.md#phase-3) · [实施与验收边界](ARCHITECTURE_PLAN.md#implementation-rules)

用代表性业务跑通共享页面、Demo / Live Repository、远端刷新和本地数据之间的完整路径。

## 开工前

接续 Phase 2 的 SDK 和覆盖清单。以 [Demo 入口](../../../lib/mobile_ui/preview_app.dart)、[DemoStore](../../../lib/mobile_ui/demo/demo_store.dart)、[正式面板](../../../lib/mobile_ui/connected/live_dashboard.dart) 和 [应用启动](../../../lib/app.dart) 为起点。

## 本次实施

- 为 Live 建立 Drift 数据库、迁移和响应式读取。按实例、账号及必要查询范围隔离数据。在私有内容落库前明确冷启动、认证失效、主动退出和删除实例时的访问及清理行为。Demo 默认使用独立内存模拟数据，无需初始化正式业务 Drift 数据库。
- 按业务域建立共享 Repository 与业务模型基础，定义 Demo / Live 数据入口。用概览、会话或管理列表等代表性业务走通响应解析、缓存呈现、联网刷新及事务更新。通用 `SuccessEnvelope.data` 涉及各域的响应类型与映射在 Phase 4A–4D 按实际需要补齐。
- 落地基础刷新调度、请求合并、时效和错误状态。依据资源权威范围处理删除和快照替换。沿用 Phase 1 的 `LiveDashboard` 实例 Key，将需要恢复的页面状态、聊天草稿和业务缓存移出随断线卸载的 Widget。草稿持久化遵循主方案的敏感字段约束，Phase 5 完善断线后的恢复时序。

## 交接

代表性页面可由两种 Repository 驱动，正式模式可先呈现本地已有数据，再接受后台刷新。记录共享模型、迁移、缓存、页面状态和草稿入口，供 Phase 4 和 Phase 5 复用。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。

## 实施记录 · 2026-12-05

概览是本阶段的代表业务。[共享模型和接口](../../../lib/data/overview/overview_repository.dart) 驱动同一个 [OverviewPage](../../../lib/mobile_ui/overview/overview_page.dart)。[Demo Repository](../../../lib/mobile_ui/demo/demo_overview_repository.dart) 读取独立的内存样例；[Live Repository](../../../lib/data/overview/live_overview_repository.dart) 组合 Phase 2 的六项 SDK 读取，将通过白名单映射的统计数字、时间及服务计数写入 SQLite。[覆盖清单](../../architecture/api/coverage.json) 已记录 Repository 入口，真实服务端验证状态仍按原口径记录。追踪 [Issue #6](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/6)。

### 数据与刷新

- [DashboardDatabase](../../../lib/data/local/dashboard_database.dart) 通过 Drift 在应用私有支持目录按需打开数据库，SQLite 在后台 isolate 执行。数据库初始版本为 1，创建时建立资源快照表。复合键包含实例、账号（面板用户名与已验证主机指纹组成的摘要）、资源和查询范围。每个范围的同步时间随快照保存。[v1 Schema](../../../drift_schemas/drift_schema_v1.json) 是后续升版迁移的起点。Phase 4B 接入会话和消息持久化时再增加相应结构表及访问策略。
- Live 概览以响应式方式加载最近一次成功同步的数据。账号在新通道完成验证后自动刷新，回到前台按两分钟时效判断，手动刷新可跳过时效。重复触发共用正在进行的请求。页面区分本地旧数据、刷新中、局部失败、整体失败及数据库错误。
- 统计是概览主片段。其他查询各自拥有独立范围，成功片段在同一事务替换，空列表会把相应计数更新为零。失败或不完整的片段保留旧数据，按各片段同步时间标明局部过期。切换账号或通道会令旧刷新失效；已入事务的刷新在写入过程中失效时回滚。数据库读取或写入失败时可继续显示本次联网结果，界面会标明缓存问题。
- 同步基础见 [RefreshGate](../../../lib/data/sync/refresh_gate.dart)。扩展新资源时先确定查询范围和完整性，再定义允许落库的字段；分页或筛选结果应使用独立范围。

### 访问与清理

| 触发场景 | 行为 |
| --- | --- |
| 冷启动 | 安全存储中的账号记录和已保存 SSH 指纹匹配时，连接期间可先显示该账号的概览聚合数据。联网后的刷新要求当前通道完成面板认证。 |
| 通道中断或主动断开 SSH | 缓存留存，暂停远端刷新。同一内存会话保留已选标签和聊天草稿。 |
| 认证失效或指纹变化 | 隐藏缓存、作废刷新和清空内存页面状态及草稿。重新验证相同账号和指纹后方可重新读取其聚合缓存。 |
| 主动退出、替换或删除实例、重置指纹 | 停止该会话的刷新，清除本机面板凭据、内存草稿和该实例的全部快照。缓存清理失败会报告错误。 |

页面继续使用实例 Key。[DashboardSession](../../../lib/services/dashboard_session.dart) 持有标签选择和按会话 ID 区分的[草稿](../../../lib/data/conversations/chat_drafts.dart)，因此页面卸载后重新打开同一会话仍可恢复未发送文字。聊天自由文本可能含密钥或私人内容，本阶段将草稿保留在内存中，进程退出后不恢复。聊天正文、配置原文、服务名称、凭据均不进入该数据库。完整导航和通信恢复时序归 Phase 5。

从项目根目录重新生成 Drift 文件及导出 Schema：

```powershell
dart run build_runner build --build-filter="lib/data/local/dashboard_database.g.dart"
dart run drift_dev schema dump lib/data/local/dashboard_database.dart drift_schemas
```

### 验证

- 隔离测试全套 44 项通过，5 项 SSH 夹具测试按默认配置跳过。最终变更后重新通过缓存、API、概览和启动页面的 17 项相关检查。静态分析无错误或警告，现有 SDK lint 提示保留。
- 核对了数据库创建及重新打开、响应式读取、实例和账号隔离、事务回滚、失败保留旧数据和迟到结果作废。修复了 Phase 2 SDK 的 JSON 名称解析冲突及 SSE 字节流转换问题，已有 API 用例通过。
- Android Debug APK 构建成功，包内包含 ARM64、ARMv7 和 x86_64 的 SQLite 原生库，ZIP 完整性校验通过。
- 真机需手动确认离线冷启动、恢复连接后的后台刷新、账号失效与主动退出后的缓存访问，以及断开后重新打开同一会话时的草稿恢复。
