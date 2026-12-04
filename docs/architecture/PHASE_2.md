# Phase 2 · 完整 API SDK 与传输协议

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-2) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

一次性交付固定上游版本的完整 API 调用能力。Phase 3 建立共享业务模型与数据层基础，Phase 4A–4D 补齐各业务域的实际响应类型、解析、映射和页面接入。

## 开工前

接续 Phase 1 的 [DashboardAuth](../../lib/services/dashboard_auth.dart) 和 [DashboardNetwork](../../lib/core/api/dashboard_network.dart)。以主方案首页记录的 AstrBot 正式版为目标，核对 `openspec/openapi-v1.yaml`、`dashboard/src/api/v1.ts` 和服务端路由、鉴权依赖及处理逻辑。沿 [AstrBotApi](../../lib/core/api/astrbot_api.dart)、认证请求及各 Live 页面追踪现有正式调用。

## 本次实施

### 规范与生成

原样保存固定提交的 OpenAPI 3.1.0 YAML。固定上游 SHA、`dart-dio` 生成器版本、生成配置、规范处理脚本、显式补丁和命令。归一化数组形式的 `type` 与混用的 `nullable`，按实际兼容性决定是否生成 3.0 副本。保留字段类型、可空性、必填与可省略的区别、开放字段及认证声明。无法等价转换的语义记录在补丁或手写适配中。核对 `json_serializable` 的 Beta 兼容风险和依赖组合，按主方案第 3.2 节处理。生成产物通过固定流程更新。

### 调用能力与鉴权

实现所有操作的请求模型、路径和参数、常规 HTTP、文件上传下载、聊天和日志 SSE，以及实际需要的 WebSocket。通过生成方法或手写适配提供调用入口，确认等价的别名复用实现。解析 HTTP 和业务信封状态，保留 `SuccessEnvelope.data` 的可解码 JSON、明确声明的响应类型和动态配置 Map。

按服务端契约区分公开操作、Dashboard Bearer Token 和支持 Developer API Key 的操作及其 scope。复用 Phase 1 的认证状态和传输，在请求及流式握手处按操作管理凭据。上游根级 `X-API-Key` 只作为规范声明记录，实际注入以服务端契约为准。区分 Dashboard Token 失效和其他凭据或公开请求失败。迁移现有原生调用，并按第 5.2 节区分版本不支持、已确认的 Legacy 路径及实际缺失的接口，依实际完整路径发请求。

### 覆盖清单与原生调用统计

交付脚本和唯一的机器可读清单。脚本从固定原始 YAML 提取 Method、完整 Path、Operation ID、Tag、Scope、认证及请求响应声明。清单同一条记录维护适用性、SDK 实现、业务域、实施批次、Repository、UI 入口及实际验证状态。重新生成时按 Method + Path 合并，保留人工记录，标记移除和待核对的操作。

按主方案第 5.1 节记录客户端与上游基线，以当前正式原生调用重新统计能匹配规范的去重操作。历史 57 项仅供追溯。动态调用无法映射时单列，规范外和 Legacy 路径单独记录。静态匹配、业务接入与实际验证分别汇报。

## 交接

交接可复现的 SDK 生成入口和清单路径。每项固定规范操作可经生成或手写入口调用，现有业务使用统一传输和鉴权。说明协议适配、序列化选择、版本限制和实际验证范围。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
