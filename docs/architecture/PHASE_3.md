# Phase 3 · 本地数据库、Repository 与同步基础

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-3) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

用代表性业务跑通共享页面、Demo / Live Repository、远端刷新和本地数据之间的完整路径。

## 开工前

接续 Phase 2 的 SDK 和覆盖清单。以 [Demo 入口](../../lib/mobile_ui/preview_app.dart)、[DemoStore](../../lib/mobile_ui/demo/demo_store.dart)、[正式面板](../../lib/mobile_ui/connected/live_dashboard.dart) 和 [应用启动](../../lib/app.dart) 为起点。

## 本次实施

- 为 Live 建立 Drift 数据库、迁移和响应式读取。按实例、账号及必要查询范围隔离数据。在私有内容落库前明确冷启动、认证失效、主动退出和删除实例时的访问及清理行为。Demo 默认使用独立内存模拟数据，无需初始化正式业务 Drift 数据库。
- 按业务域建立共享 Repository 与业务模型基础，定义 Demo / Live 数据入口。用概览、会话或管理列表等代表性业务走通响应解析、缓存呈现、联网刷新及事务更新。通用 `SuccessEnvelope.data` 涉及各域的响应类型与映射在 Phase 4A–4D 按实际需要补齐。
- 落地基础刷新调度、请求合并、时效和错误状态。依据资源权威范围处理删除和快照替换。沿用 Phase 1 的 `LiveDashboard` 实例 Key，将需要恢复的页面状态、聊天草稿和业务缓存移出随断线卸载的 Widget。草稿持久化遵循主方案的敏感字段约束，Phase 5 完善断线后的恢复时序。

## 交接

代表性页面可由两种 Repository 驱动，正式模式可先呈现本地已有数据，再接受后台刷新。记录共享模型、迁移、缓存、页面状态和草稿入口，供 Phase 4 和 Phase 5 复用。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
