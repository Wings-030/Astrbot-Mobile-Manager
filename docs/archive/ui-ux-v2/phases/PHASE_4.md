# UI/UX V2 Phase 4 · 配置系统与快捷模型切换

前置为 Phase 2–3 已提交。处理 [#11](../ISSUES.md)，完善动态编辑器与概览的快捷模型操作。

## 实施计划

- [x] 引入 AstrBot 4.30.3 官方中英文配置词典和插件配置翻译。显示名称、说明、选项标签及副标题，搜索匹配中英文译文和原始字段。
- [x] 保留服务端分类、嵌套路径、隐藏、条件及高级字段规则。系统、档案、平台、模型与插件复用编辑器，保存使用原始键和值。
- [x] 概览显示所选档案、对话模型及有序回退模型。Live 和 Demo 共用支持搜索、取消与显式保存的快捷选择页。Live 档案详情也提供快捷入口。
- [x] 复用 `profiles()`、`profile(id)`、`providers()`、`writeConfig()`，按所选档案 ID 写入。保存前重新载入完整档案并检查目标字段的并发改动。

源码入口为 [`live_admin_widgets.dart`](../../../../lib/mobile_ui/management/live_admin_widgets.dart)、[`live_core_management_page.dart`](../../../../lib/mobile_ui/management/live_core_management_page.dart)、[`live_core_management_repository.dart`](../../../../lib/data/management/live_core_management_repository.dart)、[`live_overview_page.dart`](../../../../lib/mobile_ui/overview/live_overview_page.dart) 及插件配置调用侧。

上游参考按 #11 所引 `4942cf3` 版本固定。 [文本解析器](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/composables/useConfigTextResolver.js) · [中文元数据](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/i18n/locales/zh-CN/features/config-metadata.json) · [英文元数据](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/i18n/locales/en-US/features/config-metadata.json) · [核心编辑器包装组件](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/components/config/AstrBotCoreConfigWrapper.vue)

## 验收与交付

官方资源及服务端契约均已与本机 AstrBot v4.30.3（`4942cf36c`）对照。配置文案按设备语言选择中英文。插件当前语言缺少文案时使用自身 schema 文案，核心词典找不到翻译时回退到字段名。上游未标注的配置字段保留在保存内容里。

内置 Agent 使用 `agent.config.model.provider_id` 和 `agent.config.model.fallback_provider_ids`。若档案携带旧版 `provider_settings.default_provider_id`，快捷页可编辑对话模型。外部 Agent 继续使用完整配置编辑器。快捷选择仅列出启用的对话模型，并保留已配置但当前不可选的 ID，便于移除或替换。

档案 API 接收完整内容。客户端把用户改变的模型字段合入最新快照，保留其他字段和回退顺序。同一目标字段发生变更时，需要重新载入。当前接口没有原子版本条件，重读与写入之间仍存在并发窗口。会话路由及覆盖继续由服务端独立应用。写入结果未知时，快捷页要求重新载入后才能保存。

| 验证项 | 结果 |
| --- | --- |
| 编辑器隔离测试 | 覆盖分组数据、译文和原字段搜索、高级展开规则、条件切换、插件选项文案与原值保存。 |
| 模型选择隔离测试 | 覆盖搜索、取消、回退顺序、受控读写、未知字段保留、同字段冲突、模型失效、旧档案和写入结果未知。 |
| 全量回归 | 82 项仓库测试通过，含 5 项受控 SSH 测试。Dart 静态分析无错误或警告，保留信息级提示。 |
| Android 打包 | `flutter build apk --debug --no-pub -t lib/main.dart` 通过，生成 `build/app/outputs/flutter-apk/app-debug.apk`。 |
| 设备与真实服务端 | Android 和 iOS 真机、实际档案写入及会话路由生效待手动验收。Figma 接口受额度限制，备用桥接未连接，界面依据仓库设计说明及现有 Cupertino 组件实现，画板逐像素对照待验。 |

后续整体验收按[验收标准](../ACCEPTANCE.md#阶段清单)执行。
