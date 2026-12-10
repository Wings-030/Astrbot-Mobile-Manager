# UI/UX V2 Phase 6 · 连接表单与会话交互优化

在 Phase 1–5 的基础上完成 [#8](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/8) 和 [#10](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/10) 的代码改动。设备与真实服务端复验见下表。

## 实施

- [x] 首次连接、新增和编辑服务器共用 Cupertino 分组表单。原表单用无显式样式的文字标签，`PreviewSection` 的分组标题有自己的 Cupertino 样式，普通子组件仍依赖上层样式。连接页为表单明确提供主题文字样式。标签与输入并排，窄屏及大字号下上下排列，输入采用与字段匹配的键盘类型。
- [x] 根据连接方式及认证方式显示所需字段。SSH 端口、SSH 转发主机和端口、HTTPS 自定义证书指纹默认折叠，保存仍使用当前值。折叠或切换连接方式、SSH 认证方式时保留本次编辑的对应字段，HTTP 与 HTTPS 各自保留面板地址。高级参数校验失败时展开对应设置。
- [x] 继续使用现有 SSH 指纹挑战、HTTPS 系统证书或自定义指纹校验、受控网络 HTTP 确认、服务器身份变更确认、凭据存储、重连及面板认证流程。
- [x] Demo 和 Live 的最近、项目及历史会话复用列表组件。普通模式点按进入，左滑或长按菜单触发单条删除确认。编辑模式通过导航栏全选、取消全选和完成，左侧圆圈标识选择，底栏显示数量、删除及适用的导出操作。Live 历史会话的全选作用于当前页，同一筛选范围内保留跨页选择。
- [x] Live 支持空列表和短列表下拉刷新，读取失败保留已读数据和重试入口。删除取消保留选中项，确认后的结果以重新读取的数据为准，部分失败显示数量。连接变化使之前的选择和待确认删除失效。最近及历史会话从详情返回时按列表相关变更重读。

首次连接、新增及编辑入口见 [app.dart](../../../../lib/app.dart) 和 [settings_screen.dart](../../../../lib/screens/settings/settings_screen.dart)，表单见 [connection_screen.dart](../../../../lib/screens/connection/connection_screen.dart)。列表组件及使用方见 [conversation_list_page.dart](../../../../lib/mobile_ui/conversations/conversation_list_page.dart)、[conversations_page.dart](../../../../lib/mobile_ui/conversations/conversations_page.dart)、[live_conversations_page.dart](../../../../lib/mobile_ui/conversations/live_conversations_page.dart) 和 [live_chat_records.dart](../../../../lib/mobile_ui/conversations/live_chat_records.dart)。

## 验收与交付

| 验证项 | 结果 |
| --- | --- |
| 表单隔离 Widget | 首次连接、添加和编辑入口通过。以 320 逻辑像素宽、1.4 倍字号、浅深色和模拟键盘内边距检查标签样式、布局及输入焦点前进。保存私钥口令及 SSH 转发参数通过，HTTP 与 HTTPS 地址草稿及信任确认通过。 |
| Demo 与受控 Live 会话 | 覆盖编辑、全选、取消全选、完成、底栏导出与删除取消。使用会话仓库桩验证长按与左滑确认、部分失败、下拉刷新和重试、空列表、连接切换后的确认失效、历史跨页同 ID 记录与最后一页被删除后的分页回退。 |
| 连接与认证回归 | 仓库测试覆盖受控 SSH 密码和加密私钥、主机指纹拒绝及变更、断线与登录恢复。直连和存储测试覆盖 TLS 指纹校验、受控 HTTP 地址、连接切换、凭据及数据隔离。 |
| 全量回归 | 95 项仓库测试通过，含 5 项受控 SSH 测试。Dart 静态分析无错误或警告，保留信息级提示。 |
| Android 打包 | `flutter build apk --debug --no-pub -t lib/main.dart` 通过，正式入口产物为 `build/app/outputs/flutter-apk/app-debug.apk`。 |
| 设备与真实 Live | 待手动复验 #8 报告的 iOS 字体、键盘及文件选择器，#10 报告的 iOS 手势及底栏安全区，并检查 Android 对应交互、系统安全存储和真实 AstrBot 的分页、删除及重连认证。 |

设备复验参照[阶段清单](../ACCEPTANCE.md#阶段清单)。使用 Demo 或受控数据验证删除，记录平台、版本及连接方式。
