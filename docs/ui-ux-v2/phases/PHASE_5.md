# UI/UX V2 Phase 5 · 插件工作台与首页收藏

前置为 Phase 2–4 已提交。交付插件专属 WebUI 工作台及概览自定义。

## 实施计划

- [ ] 通过现有 `installed()` 和 `pages(pluginId)` 发现可用页面，控制并发，支持页面搜索、收藏、置顶、排序与取消收藏。处理无页面、失败重试、断线、同名及一个插件多个页面。
- [ ] 收藏按服务器及账号、插件 ID、页面名联合标识并持久化，核对卸载、重装和切换服务器后的展示。
- [ ] 点击收藏复用现有 `onOpenPluginView`、WebUI 容器及可用的兼容路径。统一外围导航、加载、错误和返回，按技术条件保留页面状态。第三方 WebUI 内部由插件维护。
- [ ] 首页同步常用插件，支持模块显示、隐藏及排序，保留默认布局和固定运行状态。示例插件仅在演示数据中出现。
- [ ] 保留插件配置、模板、市场、插件源、安装、更新、失败处理和 AI 扩展等管理入口。

源码入口为 [`live_plugin_management_page.dart`](../../../lib/mobile_ui/management/live_plugin_management_page.dart)、[`live_plugin_management_repository.dart`](../../../lib/data/management/live_plugin_management_repository.dart)、[`app.dart`](../../../lib/app.dart)、[`webui_screen.dart`](../../../lib/screens/webui/webui_screen.dart) 及现有[本地存储](../../../lib/data/local/)。

## 验收与交付

按[验收标准](../ACCEPTANCE.md#阶段清单)验证收藏全流程、首页同步、重启持久化及模拟服务器和账号隔离。真实插件打开与兼容表现按测试环境记录，提交后等待 Phase 6 指令。
