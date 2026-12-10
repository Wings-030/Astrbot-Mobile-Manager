# UI/UX V2 Phase 2 · 四标签导航与一级页面重构

前置为 Phase 1 已提交。交付「概览、配置、扩展、更多」及原有业务可达性。

## 实施计划

- [x] 对照 Figma 的八张 V2 一级画板、旧版迁移索引和当前源码，更新[功能迁移清单](../MIGRATION.md)中的实际入口及 Demo、Live 和兼容差异。
- [x] Demo 和 Live 共用「概览、配置、扩展、更多」。沿用 `PreviewTabs` 的独立 Navigator。切换保留当前页面及草稿，重复点击当前标签回根，系统返回优先退出当前页。Live 换账号或退出登录时回到概览。
- [x] 配置承接档案、模型、平台、人格、子代理、会话路由和系统配置。扩展承接插件页面、管理、市场、AI 扩展、知识与自动化。更多承接会话、服务器、账号、维护、应用偏好及官方 WebUI。
- [x] 概览首屏显示服务器、AstrBot 运行时长（可取得时）、主机资源摘要及观测时间，区分实时、缓存、断线与过期。保留自动刷新并接入下拉刷新，日志一次点击可达，资源、统计、Trace 和服务详情继续可用。
- [x] 配置档案进入现有编辑器，扩展工作台进入现有插件页列表。[Phase 3](PHASE_3.md) 已接入连续日志控制台，模型快捷编辑与插件收藏分别见 Phase 4 和 Phase 5。
- [x] 沿用认证、连接、安全、主题、减少透明度和安全区支持。官方 WebUI 按现有连接条件提供，插件页面继续走原有回调与兼容分支。

源码入口为 [`dashboard_shell.dart`](../../../../lib/mobile_ui/components/dashboard_shell.dart)、[`preview_tabs.dart`](../../../../lib/mobile_ui/components/preview_tabs.dart)、[`live_dashboard.dart`](../../../../lib/mobile_ui/connected/live_dashboard.dart)、[`preview_app.dart`](../../../../lib/mobile_ui/preview_app.dart) 与 [`dashboard_feedback.dart`](../../../../lib/mobile_ui/connected/dashboard_feedback.dart)。设计参照[总体设计](../DESIGN.md#figma-对照)。

## 验收与交付

| 范围 | 结果 |
| --- | --- |
| Demo 与导航 | 覆盖四标签顺序、各自返回栈、概览快捷入口、重复点击回根、系统返回、边缘返回手势、草稿、滚动位置、窄屏大字、浅深色及减少透明度。 |
| 受控 Live Widget | 覆盖初始标签、跨标签登录、退出清理账号路由、官方 WebUI 回调、实时数据、缓存与过期、下拉刷新及资源详情。连接、认证和路由用例使用测试数据。 |
| 全量隔离测试 | 65 项通过，5 项可选 SSH 测试未启用。Dart 静态分析通过，仓库仍有信息级 lint。 |
| Android 打包 | `flutter build apk --debug --no-pub` 通过，生成 `build/app/outputs/flutter-apk/app-debug.apk`。 |
| 实机与真实 Live | 待用户验证 Android／iOS 的设备材质、安全区、手势和真实服务器联调。四个一级页面设计方向待用户确认。 |

### 一级页面截图

截图由 Flutter 隔离 Widget 渲染生成，使用 Demo 样例、402 × 874 逻辑尺寸和模拟安全区。状态栏、设备材质和系统能力由实际设备验收。Figma 的快捷模型、收藏网格及演示插件留待对应阶段接通。

| 页面 | 浅色 | 深色 |
| --- | --- | --- |
| 概览 | [截图](../screenshots/phase-2/overview-light.png) | [截图](../screenshots/phase-2/overview-dark.png) |
| 配置 | [截图](../screenshots/phase-2/configuration-light.png) | [截图](../screenshots/phase-2/configuration-dark.png) |
| 扩展 | [截图](../screenshots/phase-2/extensions-light.png) | [截图](../screenshots/phase-2/extensions-dark.png) |
| 更多 | [截图](../screenshots/phase-2/more-light.png) | [截图](../screenshots/phase-2/more-dark.png) |

验收场景见[阶段清单](../ACCEPTANCE.md#阶段清单)。[Phase 3](PHASE_3.md) 沿用本阶段交付的四标签导航和日志入口。
