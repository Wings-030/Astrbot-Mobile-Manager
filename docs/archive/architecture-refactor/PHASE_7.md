# Phase 7 · 架构收尾与版本准备

[返回实施索引](ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](ARCHITECTURE_PLAN.md#phase-7) · [实施与验收边界](ARCHITECTURE_PLAN.md#implementation-rules)

结束过渡架构，整理发布所需资料，交付给维护者验收。

## 开工前

综合 Phase 1–6 的工作区、覆盖清单和交接信息，检查 [正式入口](../../../lib/main.dart)、[预览入口](../../../lib/main_preview.dart)、[发布工作流](../../../.github/workflows/mobile-release.yml) 和 [第三方声明](../../../THIRD_PARTY_NOTICES.md)。

## 本次实施

- 审查旧调用路径、重复模型、旧页面、遗留依赖及兼容包装。确认替代业务已接入后移除相应过渡实现。
- 核对异常处理、Demo 内存数据、Live 缓存边界、敏感信息、资源释放及多服务器配置迁移，确认单活动实例的切换行为。整理发布说明、第三方声明，以及版本不支持、Legacy 路径和实际接口缺失的兼容记录。
- 整理 SDK 固定输入、归一化补丁及生成命令，核对覆盖清单中的规范来源、实际鉴权和业务接入记录可追溯。
- 检查现有 CI 与新目录和依赖的一致性，保留现有发布触发策略。同步覆盖清单及未验证范围，交给维护者安排最终构建、人工联调和双端设备验收。

## 交接

### 正式与离线入口

两套入口共用标签定义、概览和日志页面及 Repository 契约、会话列表外壳与消息时间线、管理首页和设置首页。Live 子页通过按实例和账号绑定的会话与 Repository 访问 AstrBot；Demo 的样例操作和特有交互由内存 Store 驱动。系统设置读取复用核心管理 Repository，接口结构错误进入页面重试状态。已移除旧聊天 SSE 包装及隐式读取活动服务器的存储方法。 [正式入口](../../../lib/main.dart) · [离线入口](../../../lib/main_preview.dart)

切换时先停止旧实例的通道、请求和订阅，再恢复所选实例。旧单服务器配置迁移后沿用原实例 ID、凭据、指纹和缓存，损坏的旧回环端口记录会使用系统重新分配的端口。配置目录提交后即可恢复连接，清理未移除的旧记录会随前台清理重试。概览缓存只保存派生指标，聊天缓存按实例和账号隔离并加密。退出 App 根组件时释放网络和数据库并清除进程内草稿。 [连接存储](../../../lib/core/storage/connection_store.dart) · [隐私说明](../../../PRIVACY.md)

### API 与兼容性

| 固定上游 AstrBot v4.30.3 | 静态记录 |
| --- | ---: |
| 规范路径 / 操作 | 250 / 335 |
| SDK 调用入口 | 335 |
| 正式原生调用 | 263 |
| 规范内等价别名 | 54 |
| WebUI / WebView 专用 | 13 |
| 外部客户端或平台专用 | 3 |
| 固定上游的占位接口 | 2 |
| 已记录真实联调验证 | 0 |

原始规范、生成配置、归一化与补丁均可追溯至固定提交。本阶段用固定上游 Git 对象重新提取实际路由、鉴权及原生引用，重新生成的两个 Dart 文件与已提交版本一致。 [生成与鉴权说明](PHASE_2.md#生成方法) · [机器可读覆盖清单](../../architecture/api/coverage.json)

- 已知低于 v4.29.2 的服务端缺少日志导出和 Trace 路由时，客户端提示版本不支持。缺少已确认的 v1 路由时，SDK 可回退到对应的 Legacy 登录、统计、日志或维护路径。其他缺失路由提示服务端未提供接口；业务资源 404 单独报告。 [SDK 兼容逻辑](../../../lib/core/api/astrbot_sdk.dart)
- 插件动态页面、桥接脚本和插件自定义 HTML 交给官方 WebUI。SSH 使用内嵌 WebView，系统受信任证书的 HTTPS 使用外部浏览器。指纹信任的 HTTPS 和受控 HTTP 配置用于原生面板。
- 平台连通测试固定返回 `unsupported`，插件市场分类固定返回空列表。Developer API Key 聊天 WebSocket 及平台 Webhook 归对应外部调用方。

### 发布与人工验收

正式工作流构建 `lib/main.dart`，离线预览工作流构建 `lib/main_preview.dart`。正式工作流支持手动构建和 `v*` 标签发布。`v0.3.0-beta` 的项目版本为 `0.3.0-beta+3`，双端通过 CI 后以普通 Release 发布，并设为仓库最新版。 [发布工作流](../../../.github/workflows/mobile-release.yml) · [发布说明](../../RELEASE_NOTES_0.3.0-beta.md) · [第三方声明](../../../THIRD_PARTY_NOTICES.md)

Phase 1–7 集中回归中，包含本地 SSH 夹具的 62 项 `flutter test` 全部通过。真实 API 联调、覆盖安装、局域网权限、证书、SSE 与语音重连及 WebUI 数据隔离继续由维护者在目标设备上验收。Beta 已知问题见发布说明。

相关问题见 [#1 登录恢复](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/1)、[#3 资源监控](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/3)、[#4 服务器页](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/4)、[#5 历史与实时日志](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/5) 和 [#6 原生业务覆盖](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/6)。
