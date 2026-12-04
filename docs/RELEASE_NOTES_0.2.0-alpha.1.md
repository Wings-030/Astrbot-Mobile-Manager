# v0.2.0-alpha.1

> Alpha preview. The native interface covers a subset of the AstrBot API; anything it does not handle yet stays in the WebUI.

## What's new

**A Cupertino-native mobile interface.** The app no longer opens the WebUI as its main surface. Once the SSH tunnel is up you land in a four-tab shell built with Flutter's Cupertino widgets: Overview, Conversations, Management and Settings.

**Liquid Glass navigation.** A floating bottom bar with translucent material, system reduced-transparency support and a light, dark or system appearance.

**Real AstrBot API access.** Sign in with the dashboard account and a six-digit authenticator code. Requests travel through the existing SSH tunnel to AstrBot's HTTP API; the token lives in memory and is dropped on disconnect, sign-out or app exit.

**Live statistics and service status.** Today's message count and token usage, each with a 24-hour chart that opens into a daily or weekly trend, plus the running and enabled counts for platforms, providers and plugins.

**Streaming chat over SSE.** Browse recent and historical sessions, projects and workspace text. Send text, watch replies stream in, stop generation mid-stream, rename or delete a session.

**Native resource management and maintenance.** List platforms, providers, plugins and the other resources the API exposes, toggle the supported ones, and use Settings for runtime information, a server backup and a restart.

**WebUI compatibility entry.** The original dashboard stays one tap away inside the same shell for attachments, live voice, dynamic plugin pages and advanced configuration. Both share the SSH tunnel.

## Known limitations

- Endpoint coverage follows the AstrBot version, so some resource pages can return nothing or report an unsupported operation.
- The interface is Simplified Chinese only.
- One saved connection and one AstrBot instance at a time.
- An OS suspension can interrupt an in-flight streaming reply.
- The Android package is a debug-signed APK; the iOS package is an unsigned IPA that needs your own signing.

---

# v0.2.0-alpha.1（中文）

> Alpha 预览版。原生界面只覆盖 AstrBot API 的一部分，尚未适配的操作仍回到 WebUI。

## 本次更新

**全新的 Cupertino 移动端界面。** 不再以 WebUI 作为主界面。SSH 隧道建立后直接进入四标签外壳：概览、会话、管理、设置。

**Liquid Glass 导航栏。** 悬浮底栏使用半透明材质，跟随系统的「减少透明度」设置，支持浅色、深色与跟随系统。

**真实 AstrBot API 接入。** 用面板账号和 6 位动态验证码登录，请求经现有 SSH 隧道发往 AstrBot HTTP API。令牌只存在内存中，断开连接、退出账号或关闭 App 时清除。

**实时统计与服务状态。** 今日消息数量与 Token 消耗各带 24 小时走势图，可展开为日/周趋势；同时显示平台、提供商与插件的运行和启用数量。

**SSE 流式聊天。** 浏览最近会话、历史会话、项目与工作区文本；发送文本、接收流式回复、中途停止生成，并可重命名或删除会话。

**原生资源管理与系统维护。** 查询平台、提供商、插件及 API 暴露的其他资源，启停支持的项目；设置页可查看运行信息、创建服务器备份、重启实例。

**WebUI 兼容入口。** 原面板在同一外壳内一键切换，用于附件上传、实时语音、插件动态页面和高级配置。两者共用同一条 SSH 隧道。

## 已知限制

- 接口覆盖随 AstrBot 版本变化，部分资源页可能读不到数据或提示不支持。
- 界面目前只有简体中文。
- 一次只保存一份连接配置，也只连接一个 AstrBot 实例。
- 系统挂起 App 时，正在进行的流式回复可能中断。
- Android 包为调试签名的 APK；iOS 包为未签名 IPA，需要自行签名。
