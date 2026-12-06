# Phase 2 · 完整 API SDK 与传输协议

[返回实施索引](ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](ARCHITECTURE_PLAN.md#phase-2) · [实施与验收边界](ARCHITECTURE_PLAN.md#implementation-rules)

一次性交付固定上游版本的完整 API 调用能力。Phase 3 建立共享业务模型与数据层基础，Phase 4A–4D 补齐各业务域的实际响应类型、解析、映射和页面接入。

## 开工前

接续 Phase 1 的 [DashboardAuth](../../../lib/services/dashboard_auth.dart) 和 [DashboardNetwork](../../../lib/core/api/dashboard_network.dart)。以主方案首页记录的 AstrBot 正式版为目标，核对 `openspec/openapi-v1.yaml`、`dashboard/src/api/v1.ts` 和服务端路由、鉴权依赖及处理逻辑。沿 [AstrBotApi](../../../lib/core/api/astrbot_api.dart)、认证请求及各 Live 页面追踪现有正式调用。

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

## 实施记录 · 2026-12-04

SDK 固定适配 AstrBot `v4.30.3` 的 `4942cf36c7f00f369486e58caff35780250d9b9f`。操作级鉴权和参数以该提交的路由及服务端处理逻辑为准。兼容路径对照官方 WebUI 调用。 [固定规范](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/openspec/openapi-v1.yaml) · [路由注册](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/astrbot/dashboard/api/router.py) · [官方 WebUI 调用](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/api/v1.ts)

### 生成方法

使用 Java 21、Python 3.13、PyYAML 6.0.3、OpenAPI Generator `dart-dio` 7.17.0，以及 Flutter 3.50.1 配套的 Dart 3.14.0。在仓库根目录执行，Dart 未加入 PATH 时传入 `--dart`。

```powershell
python -m pip install -r tool/astrbot_api/requirements.txt
python tool/astrbot_api/generate.py
```

[原始 YAML](../../architecture/api/openapi-v1.yaml) 与生成器 JAR 均校验固定 SHA-256。生成阶段保留 OpenAPI 3.1，将类型数组和 `nullable` 统一为显式空值分支，并按 [generator.json](../../../tool/astrbot_api/generator.json) 应用自定义模板。操作级鉴权、别名和协议差异的改写及依据见 [patches.json](../../../tool/astrbot_api/patches.json)。[dart-dio 模板](../../../tool/astrbot_api/templates/api.mustache) 生成调用方法，脚本生成 JSON 模型。产物位于 [`lib/core/api/generated/`](../../../lib/core/api/generated/)。

复核 7.17.0 的 `json_serializable` Beta 输出时，`SuccessEnvelope.data` 为 `Object?`，`SessionRuleRequest.profileId` 等字段只生成普通可空属性，构造函数无法表达省略与显式 `null` 两种调用意图。项目模型使用 `ApiField` 表示该区别，开放配置和复杂联合保留 JSON 结构。生成配置中的 `built_value` 用于加载 `dart-dio` 模板。SDK 使用 Python、Java 和 Dart formatter 生成。Drift 单独通过 `build_runner` 生成数据库代码。 [dart-dio 生成器文档](https://openapi-generator.tech/docs/generators/dart-dio/)

重审服务端路由时指定持有固定提交的上游 Git 仓库，并重采集正式原生引用。脚本直接读取 Git 对象。

```powershell
python tool/astrbot_api/generate.py --upstream-git F:/AstrBot --refresh-native
```

`--upstream-git` 重新提取 `server.source`、处理函数和实际鉴权。`--refresh-native` 刷新正式调用点与兼容路由的源码行号。`clientBaseline` 是 Phase 2 的历史比较基线，当前汇总读取 `counts`，真机与服务端结果记录在各操作的 `verification`。 [Phase 7 交接](PHASE_7.md)

### 协议与版本兼容

- Dashboard Bearer、Developer API Key 与公开请求采用各自的鉴权规则。Developer API Key 由调用者显式提供，SDK 只向允许的操作发送。Live Chat 和 Unified Chat WebSocket 按协议使用 Dashboard JWT 查询参数，Open API Chat WebSocket 使用 `X-API-Key`。传输绑定同一 SSH 实例与通道代次。
- 聊天发送、恢复、重新生成、线程及适用的交互动作支持 SSE。聊天可通过 `run_id` 恢复。日志支持 GET SSE 和 `Last-Event-ID`，补发范围由服务端日志缓存决定。上传支持 multipart、文本和适用的二进制请求，下载按流返回字节。备份下载接受 Dashboard Bearer 或显式 `token`。
- 仅在路由级 404 或 405 时调用 SDK 中已确认的 Legacy 路径，例如 `GET /api/stat/start-time`。认识的旧版本会收到已知不支持功能的提示，业务资源 404 单独报告。

### 覆盖与验收

唯一机器可读清单为 [coverage.json](../../architecture/api/coverage.json)。脚本按 Method + 完整 Path 合并，刷新规范和 SDK 生成字段，保留适用性、业务域、Repository、UI 与验证记录。删除的操作和契约变更会标记待核对。

| 证据维度 | Phase 2 结果 |
| --- | --- |
| 固定规范 | 250 条路径，335 项去重操作 |
| SDK | 335 项均有入口 |
| 正式原生静态调用 | 57 项匹配规范，约 17.0%，另有 5 项具备可达的 Legacy 回退 |
| 现有 UI 来源 | 57 项可追溯到页面或页面触发的调用 |
| 规范外及 Legacy 清单 | 4 项规范外 v1 路由，223 项 Legacy 路由 |
| Repository 接入与实际验证 | 0 项接入新 Repository，0 项完成真实验证 |

57 项基于客户端 `a289c5fffe8df996f243da606170f42c74ca0558` 重新追踪。认证、概览、会话、管理与设置共用 SDK。原生静态统计排除了 Demo、测试、WebUI 和未由正式页面调用的生成方法，现有动态管理路径均映射到固定操作。

已完成 SDK 生成、离线依赖解析和源码核对。Flutter analyze、软件测试、构建、真实服务端联调及 iOS/Android 真机行为待维护者验收。Issue #5 的日志协议已接通 SDK，历史日志字段映射和实时日志页面归 Phase 4A。Issue #6 的 SDK 层已覆盖，业务数据层和页面迁移按 Phase 3、4 推进。 [Issue #5](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) · [Issue #6](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/6)
