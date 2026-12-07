# UI/UX V2 Phase 6 · 连接表单与会话交互优化

前置为 Phase 1–5 已提交。处理 [#8、#10](../ISSUES.md)，覆盖连接表单和会话交互。

## 实施计划

- [ ] 检查 `_field()`、`PreviewPage` 和 `PreviewSection` 的文字样式继承及布局。首次连接、新增和编辑统一为紧凑的 Cupertino 分组表单，显示各连接方式所需字段，高级项折叠并保留已保存值和可编辑性。
- [ ] 保留 SSH 密码／私钥、HTTP/HTTPS、局域网及虚拟组网、凭据存储、指纹和证书验证、重连及认证流程。
- [ ] 会话列表导航栏提供编辑、全选和完成，稳定展示选择圆圈与已选数量。使用独立批量删除栏和确认。普通模式支持点按进入、左滑删除和长按菜单。
- [ ] 将通用选择和编辑交互复用于适合的相关页面，检查历史会话和 Demo，沿用 Phase 1 的刷新及重试规范。

源码入口为 [`connection_screen.dart`](../../../lib/screens/connection/connection_screen.dart)、[`settings_screen.dart`](../../../lib/screens/settings/settings_screen.dart)、[`live_conversations_page.dart`](../../../lib/mobile_ui/conversations/live_conversations_page.dart)、[`conversation_list_page.dart`](../../../lib/mobile_ui/conversations/conversation_list_page.dart) 和 [`live_chat_records.dart`](../../../lib/mobile_ui/conversations/live_chat_records.dart)。

## 验收与交付

按[验收标准](../ACCEPTANCE.md#阶段清单)在 Demo 或受控数据验证表单文字、输入、键盘、窄屏、认证方式、高级参数及主题，检查会话的选择、取消、删除确认和下拉刷新。记录安全流程及真机报告的复验范围，提交后等待 Phase 7 指令。
