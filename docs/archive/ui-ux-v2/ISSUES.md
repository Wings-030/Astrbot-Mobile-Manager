# UI/UX V2 · 关联 Issue

2026-12-10 核对 GitHub，当前仓库 Issue 均已关闭。下表记录 V2 修复及验证范围。 [仓库 Issue](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues)

| Issue | 阶段 | 现状与修复目标 |
| --- | --- | --- |
| [#7 管理资源列表中的刷新入口与业务条目混排](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/7) | [Phase 1](phases/PHASE_1.md) | 普通和分页管理列表已改为下拉刷新。短列表、空态、失败重试和断线快照已通过隔离测试及 Android 受控验收。 |
| [#8 服务器连接表单文字样式异常及布局不统一](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/8) | [Phase 6](phases/PHASE_6.md) | 连接入口统一使用 Cupertino 分组表单。Phase 7 在 Android 实操首次连接和新增 SSH／HTTPS，调整连接状态及 SSH 指纹页的缺省文字样式。原报告的 iOS 真机表现待复验。 |
| [#9 点击管理列表条目无法打开详情页面，仅触发刷新](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/9) | [Phase 1](phases/PHASE_1.md) | 已修正异步详情导航使用的上下文。模型、更新公告和 Trace 的详情导航已通过 Android 受控验收，只读返回保留原列表状态，写入后按需刷新。 |
| [#10 会话列表批量选择及删除交互不符合 Cupertino 设计风格](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/10) | [Phase 6](phases/PHASE_6.md) | Live 与 Demo 共用列表编辑和删除交互。Phase 7 在 Android Demo 实操全选、取消批量删除、长按及左滑删除。iOS 手势和真实 Live 待复验。 |
| [#11 动态配置编辑器缺少国际化解析及配置分类](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/11) | [Phase 4](phases/PHASE_4.md) | 共享编辑器已接入官方中英文词典和插件翻译。译文搜索、条件及原值保存已通过隔离测试。Phase 7 在 Android 打开受控档案分组，实测快捷保存、失败重试及回读。 |
| [#12 日志页面信息密度过低及连续阅读体验不足](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/12) | [Phase 3](phases/PHASE_3.md) | 连续控制台已提供正序正文、堆栈和实时跟随。Phase 7 在 Android 实操筛选、逐条查看、滚动暂停、前台恢复及脱敏 ZIP 保存。真实 Live 和 iOS 待验收。 |
| [#13 应用长时间处于后台后无法自动恢复服务器连接](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/13) | `17605d5`、[Phase 7](phases/PHASE_7.md#13-连接恢复) | 返回前台时替换未完成的连接及探测任务，必要时重连并验证面板会话。Android 受控复测与 iOS 真机待验范围记录于 Phase 7。 |

相关源码、复现证据及真机待验项见各阶段报告。

## 归档时已关闭的 Issue 与回归范围

| Issue | V2 应保留的能力 |
| --- | --- |
| [#1 SSH 重连后 AstrBot 登录状态丢失](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/1) | SSH 重连、登录恢复和会话失效处理。 |
| [#3 概览页缺少系统资源监控](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/3) | 主机与 AstrBot 进程的观测数据、缓存及观测时间。 |
| [#4 首次连接及服务器配置页面 UI 未统一](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/4) | Cupertino 基础体验及主机指纹、证书、凭据流程。#8 补充文字样式和表单布局。 |
| [#5 日志解析异常及缺少实时日志](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) | 日志正文及级别解析、历史和 SSE、重连、续接、去重及后台生命周期。 |
| [#6 正式客户端 API 接入及功能完整性不足](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/6) | 现有 Live 接入、Demo 和 WebUI 兼容。当前覆盖和兼容按仓库 API 清单及源码核对。 |

阶段报告记录 Issue 的源码、复现与验收结果。GitHub 状态仅按用户授权更新。
