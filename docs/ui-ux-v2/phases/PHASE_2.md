# UI/UX V2 Phase 2 · 四标签导航与一级页面重构

前置为 Phase 1 已提交。交付「概览、配置、扩展、更多」及原有业务可达性。

## 实施计划

- [ ] 基于[功能迁移清单](../MIGRATION.md)对照旧版 Figma 和当前代码，逐项确认旧入口、新入口、业务页面，以及 Demo、Live 和兼容入口。
- [ ] 更新 `DashboardShell`、`DashboardTab`、`LiveDashboard`、`MobilePreviewApp`、登录提示、账号返回以及概览的设置快捷入口。沿用 `PreviewTabs` 独立 Navigator，复核初始索引、当前页、返回栈、系统返回和重复点击标签的回根行为。
- [ ] 拆分管理入口为配置与扩展。更多承接旧设置、会话和官方 WebUI。优先复用业务页面及 `openLiveResource()`、`openCoreAdministration()`、`openPluginAdministration()` 等路由。
- [ ] 概览首屏提供真实运行状态、资源摘要、日志和统计／服务详情入口，区分实时、缓存、断线及过期，保留自动刷新并支持下拉。
- [ ] 先接通现有配置编辑器、插件页面、日志和会话。Phase 3–5 再启用控制台、快捷模型选择、插件收藏等专项功能。未接通的增强隐藏，已有可用路径继续提供。
- [ ] 保留认证、连接和安全流程，沿用浅深色、减少透明度、材质及安全区支持。

源码入口为 [`dashboard_shell.dart`](../../../lib/mobile_ui/components/dashboard_shell.dart)、[`preview_tabs.dart`](../../../lib/mobile_ui/components/preview_tabs.dart)、[`live_dashboard.dart`](../../../lib/mobile_ui/connected/live_dashboard.dart)、[`preview_app.dart`](../../../lib/mobile_ui/preview_app.dart) 与 [`dashboard_feedback.dart`](../../../lib/mobile_ui/connected/dashboard_feedback.dart)。设计参照[总体设计](../DESIGN.md#figma-对照)。

## 验收与交付

按[验收标准](../ACCEPTANCE.md#阶段清单)验证四标签、返回和跨标签、完整二级入口、登录与退出及浅深色。更新迁移表和页面截图，提交后由用户确认四个一级页面设计方向，等待 Phase 3 指令。
