# UI/UX V2 · 关联 Issue

2026-12-07 核对 GitHub，共六项开放，对应 #7–#12。下表的代码线索来自归档基线 `3268c15`。实施前查看 Issue 原文、评论、最新状态与代码，核实是否已有修复。 [仓库 Issue](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues)

| Issue | 阶段 | 现状与修复目标 |
| --- | --- | --- |
| [#7 管理资源列表中的刷新入口与业务条目混排](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/7) | [Phase 1](phases/PHASE_1.md) | `LiveAdminCatalog` 仍在资源区末尾渲染「刷新」。统一采用下拉刷新，同步核对分页列表，保留离线快照、加载、空状态及失败重试。 |
| [#8 服务器连接表单文字样式异常及布局不统一](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/8) | [Phase 6](phases/PHASE_6.md) | 真机报告大红字及黄下划线。`ConnectionScreen._field()` 中标签样式继承需验证，首次配置与添加或编辑已有共同的 `ConnectionScreen` 调用入口。统一分组、字段样式、键盘及高级项，保留安全流程。 |
| [#9 点击管理列表条目无法打开详情页面，仅触发刷新](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/9) | [Phase 1](phases/PHASE_1.md) | 模型和 AstrBot 更新日志是真机报告的复现入口。源码中普通和分页列表都有打开条目后调用 `_reload()` 的路径。忙碌状态导致上下文失效是 Issue 的原因假设，需验证组件身份及异步导航。只读路径与写入后刷新应独立。 |
| [#10 会话列表批量选择及删除交互不符合 Cupertino 设计风格](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/10) | [Phase 6](phases/PHASE_6.md) | Live 最近会话的选择、删除和刷新仍与数据行混排。改为原生编辑交互、独立批量栏、滑动删除、长按菜单及下拉刷新，检查历史与 Demo 对应页面。 |
| [#11 动态配置编辑器缺少国际化解析及配置分类](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/11) | [Phase 4](phases/PHASE_4.md) | 动态字段直接读取 `description` 等元数据。核对 `configEditorData()` 和公共编辑器的分组、层级与条件，按上游版本接入官方中英文及插件翻译，复核共享调用方与配置写入。 |
| [#12 日志页面信息密度过低及连续阅读体验不足](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/12) | [Phase 3](phases/PHASE_3.md) | 现在按逐条卡片渲染且最新在前，长日志在详情中完整显示。改为连续控制台，保留订阅、重连、去重和诊断包导出，评估现有 500 条客户端缓冲。 |

相关源码和实施步骤见各 Phase 文档。原 Issue 的原因分析与真机报告需要在阶段验收时补充复现或验证证据。

## 已关闭 Issue 与回归范围

| Issue | V2 应保留的能力 |
| --- | --- |
| [#1 SSH 重连后 AstrBot 登录状态丢失](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/1) | SSH 重连、登录恢复和会话失效处理。 |
| [#3 概览页缺少系统资源监控](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/3) | 主机与 AstrBot 进程的观测数据、缓存及观测时间。 |
| [#4 首次连接及服务器配置页面 UI 未统一](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/4) | Cupertino 基础体验及主机指纹、证书、凭据流程。#8 补充文字样式和表单布局。 |
| [#5 日志解析异常及缺少实时日志](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) | 日志正文及级别解析、历史和 SSE、重连、续接、去重及后台生命周期。 |
| [#6 正式客户端 API 接入及功能完整性不足](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/6) | 现有 Live 接入、Demo 和 WebUI 兼容。当前覆盖和兼容按仓库 API 清单及源码核对。 |

阶段报告记录 Issue 的源码、复现与验收结果。GitHub 状态仅按用户授权更新。
