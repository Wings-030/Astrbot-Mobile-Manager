# UI/UX V2 Phase 4 · 配置系统与快捷模型切换

前置为 Phase 2–3 已提交。处理 [#11](../ISSUES.md)，完善动态编辑器与概览的快捷模型操作。

## 实施计划

- [ ] 建立与 AstrBot 版本对应的官方中英文翻译资源和插件元数据解析。支持名称、说明、选项及回退，搜索同时匹配译文与原始字段。
- [ ] 恢复分类、嵌套、隐藏、条件和高级规则，适用键值原样提交。核对系统、档案、平台、模型及插件的共享编辑入口。
- [ ] 实现档案选择、对话及回退模型选择与搜索。保留完整动态编辑器、显式保存、取消和错误处理。提供商及模型源使用各自的管理路径。
- [ ] 首页显示所选档案及其配置模型，复用 `profiles()`、`profile(id)`、`providers()`、`writeConfig()`。确认模型 ID／类型、原始配置路径、路由和 schema。按现有写入契约保留未知及未编辑字段、其他档案和会话路由，核对并发冲突处理。

源码入口为 [`live_admin_widgets.dart`](../../../lib/mobile_ui/management/live_admin_widgets.dart)、[`live_core_management_page.dart`](../../../lib/mobile_ui/management/live_core_management_page.dart)、[`live_core_management_repository.dart`](../../../lib/data/management/live_core_management_repository.dart)、[`live_overview_page.dart`](../../../lib/mobile_ui/overview/live_overview_page.dart) 及插件配置调用侧。

上游参考按 #11 所引 `4942cf3` 版本固定。 [文本解析器](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/composables/useConfigTextResolver.js) · [中文元数据](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/i18n/locales/zh-CN/features/config-metadata.json) · [英文元数据](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/i18n/locales/en-US/features/config-metadata.json) · [核心编辑器包装组件](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/components/config/AstrBotCoreConfigWrapper.vue)

## 验收与交付

按[验收标准](../ACCEPTANCE.md#阶段清单)检查分类、搜索、条件、模型选择、保存与取消。使用受控数据验证目标字段、未编辑字段、路由和冲突。记录共享调用方和测试环境，提交后等待 Phase 5 指令。
