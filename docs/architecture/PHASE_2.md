# Phase 2 · 完整 API SDK 与传输协议

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-2) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

基于固定的上游版本生成完整 SDK，并补足规范无法表达的传输和返回契约。

## 开工前

接续 Phase 1 的统一网络层。以主方案首页记录的 AstrBot 正式版为目标，核对上游 `openspec/openapi-v1.yaml`、`dashboard/src/api/v1.ts` 和对应服务端处理逻辑。当前客户端调用从 [AstrBotApi](../../lib/core/api/astrbot_api.dart) 和各 Live 页面追踪。

## 本次实施

- 固定生成器版本、配置、规范补丁和生成命令，以完整规范生成 SDK。按操作区分生成方法、手写适配及明确归属的别名或不适用项。
- 处理常规 JSON、业务错误信封、开放配置结构、上传下载、聊天 SSE、日志 SSE 及上游实际提供的 WebSocket。协议适配共享 Phase 1 的认证和连接边界。
- 迁移现有客户端请求到统一网络层。建立唯一的 API 覆盖清单，记录基线、调用入口和验证状态，供后续阶段持续更新。

## 交接

完整 SDK 的来源和生成方式可复现，每项固定规范操作有归属，现有业务使用统一传输。说明手动适配和依赖组合的现有验证范围，交接覆盖清单路径。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
