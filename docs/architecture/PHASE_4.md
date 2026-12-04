# Phase 4 · 全量真实业务接入与 UI 迁移

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-4) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

沿用 Phase 2 的 API 覆盖清单和 Phase 3 的数据层，完成所有适用于移动端的业务。按 4A → 4B → 4C → 4D 顺序执行，可在新对话中指定单个批次。

## 开工前

每个批次从当前工作区和同一份覆盖清单继续，先检查前一批次落地的共享实现。主要入口在 [概览](../../lib/mobile_ui/overview)、[会话](../../lib/mobile_ui/conversations)、[管理](../../lib/mobile_ui/management) 和 [设置](../../lib/mobile_ui/settings)。

## 本次实施

<a id="phase-4a"></a>

### Phase 4A · 概览与系统状态

迁移运行状态、系统和进程资源、使用统计与适用诊断。修复历史日志字段解析并接入实时日志 SSE，实现查看、筛选和订阅生命周期。对应 [Issue #3](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/3) 和 [Issue #5](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) 的业务接入。

<a id="phase-4b"></a>

### Phase 4B · 会话与通信

迁移聊天、流式回复、停止生成、历史、会话分组、项目及工作区、文件和附件。接入上游支持且适用于移动端的实时多媒体、统一聊天及 IM 能力。处理分页、上传下载、消息状态及基本的去重和恢复。

<a id="phase-4c"></a>

### Phase 4C · 核心管理功能

迁移消息平台、机器人实例、模型及模型源、插件及市场、系统配置、配置档案、路由、命令和工具。完成上游支持的管理操作，统一动态表单及敏感字段处理。

<a id="phase-4d"></a>

### Phase 4D · 扩展管理与系统维护

迁移人格、Agent、知识库、MCP、Skills、计划任务、认证及 API Key 管理、适用权限、备份、恢复、更新、依赖管理、Trace、Changelog、T2I 和其余适用业务。汇总兼容别名、外部专用能力及动态插件网页的归属。

## 交接

每个批次更新同一份覆盖清单，记录代码接入和验证状态。四个批次全部完成、正式模式使用共享页面、所有适用业务有真实操作路径、过渡实现完成迁移后，Phase 4 才算完成。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
