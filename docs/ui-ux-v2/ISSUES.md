# UI/UX V2 · 关联 Issue

2026-12-07 归档时，V2 跟踪六项开放 Issue（#7–#12）。下表随阶段交付更新实现和验证记录。GitHub 开闭状态以仓库为准。 [仓库 Issue](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues)

| Issue | 阶段 | 现状与修复目标 |
| --- | --- | --- |
| [#7 管理资源列表中的刷新入口与业务条目混排](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/7) | [Phase 1](phases/PHASE_1.md) | 普通和分页管理列表已改为下拉刷新。短列表、空态、失败重试和断线快照已通过隔离测试及 Android 受控验收。 |
| [#8 服务器连接表单文字样式异常及布局不统一](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/8) | [Phase 6](phases/PHASE_6.md) | 真机报告大红字及黄下划线。`ConnectionScreen._field()` 中标签样式继承需验证，首次配置与添加或编辑已有共同的 `ConnectionScreen` 调用入口。统一分组、字段样式、键盘及高级项，保留安全流程。 |
| [#9 点击管理列表条目无法打开详情页面，仅触发刷新](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/9) | [Phase 1](phases/PHASE_1.md) | 已修正异步详情导航使用的上下文。模型、更新公告和 Trace 的详情导航已通过 Android 受控验收，只读返回保留原列表状态，写入后按需刷新。 |
| [#10 会话列表批量选择及删除交互不符合 Cupertino 设计风格](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/10) | [Phase 6](phases/PHASE_6.md) | Live 最近会话的选择、删除和刷新仍与数据行混排。改为原生编辑交互、独立批量栏、滑动删除、长按菜单及下拉刷新，检查历史与 Demo 对应页面。 |
| [#11 动态配置编辑器缺少国际化解析及配置分类](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/11) | [Phase 4](phases/PHASE_4.md) | 动态字段直接读取 `description` 等元数据。核对 `configEditorData()` 和公共编辑器的分组、层级与条件，按上游版本接入官方中英文及插件翻译，复核共享调用方与配置写入。 |
| [#12 日志页面信息密度过低及连续阅读体验不足](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/12) | [Phase 3](phases/PHASE_3.md) | 连续控制台已提供正序正文、堆栈、跟随和紧凑工具栏。订阅、重连、去重和脱敏 ZIP 已通过隔离验证，设备和真实 Live 待验收。 |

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
