# UI/UX V2 Phase 1 · 公共组件与导航基础修复

前置为最新 `main` 及本目录归档。处理 [#7、#9](../ISSUES.md)，范围限于管理列表的通用刷新和异步导航。

## 实施计划

- [ ] 复现模型详情及版本公告的更新日志条目点击后停留在原列表的问题。检查条目向回调传递的 `BuildContext`、加载组件插入时的组件身份、异步请求后 `context.mounted` 与实际 Navigator。同步核对普通及分页列表调用方。
- [ ] 只读条目打开及返回时保留列表、筛选与分页状态。写入按结果更新；保留加载、失败反馈、结果未知后的必要刷新。
- [ ] 将普通资源列表的刷新迁到 Cupertino 下拉，检查分页入口，保留当前页语义、离线快照、空态、加载及失败重试。页面级操作使用独立区域。
- [ ] 保持现有四标签及业务页面结构。后续阶段各自处理首页、配置、日志和插件工作台。

源码入口为 [`live_admin_widgets.dart`](../../../lib/mobile_ui/management/live_admin_widgets.dart)、[`live_admin_pagination.dart`](../../../lib/mobile_ui/management/live_admin_pagination.dart)、[`live_core_management_page.dart`](../../../lib/mobile_ui/management/live_core_management_page.dart) 和 [`live_maintenance_page.dart`](../../../lib/mobile_ui/settings/live_maintenance_page.dart)。

## 验收与交付

按[验收标准](../ACCEPTANCE.md#阶段清单)验证资源刷新、失败重试、模型和版本公告导航、返回及副作用。记录真实 Live 问题的复现及验证范围。输出共享列表的行为变化和典型调用方，提交后等待 Phase 2 指令。
