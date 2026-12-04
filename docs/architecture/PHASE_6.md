# Phase 6 · 多连接方式与连接 UI 统一

[返回实施索引](../ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](../ARCHITECTURE_PLAN.md#phase-6) · [实施与验收边界](../ARCHITECTURE_PLAN.md#implementation-rules)

沿用已有业务架构接入直连，并将首次连接和服务器配置迁移至现有 Cupertino 设计。

## 开工前

继续使用已完成的 Connection Manager、Auth Manager 和 Repository。先读 [首次连接界面](../../lib/screens/connection/connection_screen.dart)、[连接状态界面](../../lib/screens/connection/connection_status.dart)、[Android 网络配置](../../android/app/src/main/res/xml/network_security_config.xml) 和 [iOS Info.plist](../../ios/Runner/Info.plist)。对应 [Issue #4](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/4)。

## 本次实施

- 在现有 SSH 之外接入 HTTPS 及受控网络 HTTP，通过统一直连通道处理局域网和用户自行建立的虚拟组网地址。
- 按实例执行证书或显式信任策略，处理平台网络限制和权限错误。明确服务器身份确认和不同通道复用会话、缓存的条件。
- 统一首次连接、服务器编辑、连接状态、错误反馈和主机指纹确认页面。WebUI 入口继续按实际来源边界管理。

## 交接

不同连接方式能进入同一业务层，连接配置和错误反馈使用统一界面。记录证书、ATS、Android 明文和双端设备上的待验收能力。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
