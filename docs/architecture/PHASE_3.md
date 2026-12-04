# Phase 3 · 本地数据库、Repository 与同步基础

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-3) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

用代表性业务跑通共享页面、Demo / Live Repository、远端刷新和本地数据之间的完整路径。

## 开工前

接续 Phase 2 的 SDK 和覆盖清单。以 [Demo 入口](../../lib/mobile_ui/preview_app.dart)、[DemoStore](../../lib/mobile_ui/demo/demo_store.dart)、[正式面板](../../lib/mobile_ui/connected/live_dashboard.dart) 和 [应用启动](../../lib/app.dart) 为起点。

## 本次实施

- 建立 Drift 数据库、迁移与响应式读取。按实例、账号及必要查询范围隔离数据。在私有内容落库前明确冷启动、认证失效、主动退出和删除实例时的访问及清理行为。
- 按业务域建立共享 Repository 和必要模型，定义 Demo / Live 的数据入口。用概览、会话或管理列表等代表性业务走通缓存呈现、联网刷新及事务更新。
- 落地基础刷新调度、请求合并、时效和错误状态。依据资源权威范围处理删除和快照替换，离线草稿遵循主方案的敏感字段约束。

## 交接

代表性页面可由两种 Repository 驱动，正式模式可先呈现本地已有数据，再接受后台刷新。记录迁移、缓存和共享页面入口，供 Phase 4 复用。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
