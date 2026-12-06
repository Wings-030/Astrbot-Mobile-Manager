# Phase 1 · 连接、认证与统一网络层

[返回实施索引](ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](ARCHITECTURE_PLAN.md#phase-1)

Phase 1 已完成代码实现，处理同一 AstrBot 实例在 SSH 重连或 App 冷启动后丢失原生登录状态的问题。关联 [Issue #1](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/1)。

## 连接与实例身份

实例 ID 由已保存的 SSH 主机、端口、SSH 用户名和 AstrBot 转发目标派生。连接服务用当前回环地址和通道代次标识一次可用的转发。同一实例可以在重新连接后使用新的本地端口。SSH 隧道、主机指纹确认、退避和清理逻辑继续使用，旧版连接配置、SSH 凭据和优先复用的 WebUI 端口可以直接读取。[连接配置](../../../lib/models/connection_profile.dart) · [连接控制器](../../../lib/services/connection_controller.dart) · [配置存储](../../../lib/core/storage/connection_store.dart)

## 原生登录与 WebUI

应用持有原生会话，每个实例在安全存储中保存一份面板账号、Token 和 SSH 主机指纹。冷启动时，应用在 SSH 通道可用后带 Token 请求 `GET /api/v1/stats/version`，成功后恢复登录。已登录的实例重连时保留会话，并在新通道上重新检查 Token。登录沿用上游的面板初始化检查和 TOTP 流程。[应用入口](../../../lib/app.dart) · [原生会话](../../../lib/services/dashboard_session.dart) · [认证服务](../../../lib/services/dashboard_auth.dart)

- 网络中断、超时和 HTTP 403 保留已保存的 Token。使用当前 Token 的请求收到 HTTP 401 时，应用清除凭据并提示重新登录。迟到的响应不能清除新会话。
- 主动断开停止自动重连并保留原生登录凭据。退出原生账号会清除该实例的本机 Token。切换实例后，原生会话只读取新实例的凭据。
- 重置 SSH 主机指纹会清除当前实例的登录凭据。恢复会话时发现 SSH 主机指纹与记录不一致，也会清除对应的原生凭据。
- WebUI 通过系统 WebView 管理自己的登录状态。切换服务器目标时清理 WebView 站点数据。原生 Token 只用于原生 API 请求。[WebUI 入口](../../../lib/screens/webui/webui_screen.dart)

## 统一 Dio 请求入口

现有原生业务请求和聊天流通过 `AstrBotApi` 兼容层使用同一套 Dio 传输。通道换代时取消旧请求和流，并关闭旧连接池。允许重试的 GET 在同一实例的通道恢复后最多重试一次，等待时间上限为 10 秒。创建会话的 GET、写操作和聊天流均禁用自动重试。[Dio 请求入口](../../../lib/core/api/dashboard_network.dart) · [原生 API 兼容层](../../../lib/core/api/astrbot_api.dart)

Phase 1 的连接方式为 SSH。本阶段的传输层供 [Phase 2 SDK](PHASE_2.md) 使用，直连和连接界面统一由 [Phase 6](PHASE_6.md) 实施。
