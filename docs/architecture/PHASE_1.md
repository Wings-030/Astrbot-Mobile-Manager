# Phase 1 · 连接、认证与统一网络层

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-1) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

先修复同一实例重连或冷启动后原生登录状态丢失的问题，建立 API 请求共用的连接和认证边界。

## 开工前

先读 [应用入口](../../lib/app.dart)、[连接控制器](../../lib/services/connection_controller.dart)、[配置存储](../../lib/core/storage/connection_store.dart)、[原生会话](../../lib/mobile_ui/connected/dashboard_session.dart) 和 [WebUI 入口](../../lib/screens/webui/webui_screen.dart)。结合 [Issue #1](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/1) 核对当前行为。

## 本次实施

- 将稳定实例身份、当前转发地址和通道 generation 分开。复用现有 SSH 隧道、主机指纹校验、退避和清理逻辑，处理旧版连接配置和凭据。
- 将 Dashboard Token 持久化及恢复移到应用级会话服务。区分通道暂不可用、Token 失效、主动断开和主动退出。保留 TOTP 登录及 WebUI 独立会话边界。
- 建立统一 Dio 请求入口，处理通道切换、旧请求取消、连接池刷新和安全重试。现有业务可经短期兼容入口迁移。

## 交接

源码路径能说明同一实例换端口时如何保留有效会话，切换实例或主动退出时如何隔离凭据，以及失效请求如何结束。Phase 1 的实际通道只有 SSH，直连和连接界面统一由 Phase 6 实施。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
