# UI/UX V2 Phase 5 · 插件工作台与首页收藏

Phase 2–4 已提交。Phase 5 接入插件 WebUI 工作台和概览自定义。

## 实施计划

- [x] 扩展页的「插件页面」进入工作台。通过 `installed()` 和 `pages(pluginId)` 读取独立页面，每轮最多并行请求四个插件。以插件 ID 和页面名区分同名条目。搜索匹配显示名、原始标识和描述。
- [x] 从页面行的操作菜单收藏、取消、置顶，或在置顶组和普通组内上移及下移。Live 的收藏与模块布局按本机服务器实例和面板账号信任范围保存。Demo 延用内存样例，改动在本次预览会话内生效。
- [x] 工作台与概览复用 `onOpenPluginView`。SSH 使用内嵌 WebView 的加载进度、失败重试和原生返回，受信任的直连 HTTPS 使用系统浏览器。发现接口失败时，可按连接条件转到 AstrBot WebUI 查找。
- [x] 概览展示最多四个常用插件，按置顶及收藏顺序排列。「编辑」提供模块显隐、排序和恢复默认布局。运行状态固定显示，常用插件随收藏同步。
- [x] 保留安装、更新、失败修复、插件配置、配置文件和模板、市场、插件源及 AI 扩展的管理入口。

工作台入口见 [`plugin_workbench_page.dart`](../../../../lib/mobile_ui/management/plugin_workbench_page.dart)，页面发现及状态见 [`live_plugin_management_repository.dart`](../../../../lib/data/management/live_plugin_management_repository.dart) 和 [`plugin_workbench.dart`](../../../../lib/data/management/plugin_workbench.dart)。概览编辑见 [`overview_module_settings.dart`](../../../../lib/mobile_ui/overview/overview_module_settings.dart)。连接偏好和 WebUI 宿主见 [`connection_store.dart`](../../../../lib/core/storage/connection_store.dart)、[`app.dart`](../../../../lib/app.dart) 和 [`webui_screen.dart`](../../../../lib/screens/webui/webui_screen.dart)。

连接中断时，工作台保留收藏供整理，已读取的页面带有离线提示。部分插件读取失败时，其余结果仍可用。确认页面消失后，工作台保留不可用收藏，概览隐藏对应快捷入口。使用相同插件 ID 和页面名重装后，刷新即可恢复入口。退出账号后隐藏其收藏，重新登录同一账号时恢复。删除服务器会清理该服务器保存的首页设置。

## 验收与交付

| 验证项 | 结果 |
| --- | --- |
| Live 受控接口与本机存储 | 覆盖四路并发上限、同名和多页面、部分失败、断线、卸载重装、服务器及账号隔离、过期请求和重建后的持久化。 |
| Demo 隔离 Widget | 覆盖搜索、收藏与置顶、概览直达页面、模块排序和隐藏、恢复默认布局。 |
| 全量回归 | 88 项仓库测试通过，含 5 项受控 SSH 测试。Flutter 静态分析无错误或警告，保留信息级提示。 |
| Android 打包 | `flutter build apk --debug --no-pub -t lib/main.dart` 通过，产物为 `build/app/outputs/flutter-apk/app-debug.apk`。 |
| 设备与真实插件 | 待手动验收 Android／iOS 的 WebView 返回、相同页面的状态恢复、直连浏览器交接、真实插件及旧版服务端。 |

返回按钮回到来源页面并保留工作台搜索和列表位置。内嵌页面仍在同一宿主且停留于同一地址时，重新打开可复用当前网页。其他地址或宿主重建时重新加载目标页面。系统浏览器及第三方插件负责各自的登录和页面状态。

手动验收步骤见[阶段清单](../ACCEPTANCE.md#阶段清单)。连接表单与会话交互见 [Phase 6](PHASE_6.md)。
