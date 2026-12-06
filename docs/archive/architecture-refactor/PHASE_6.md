# Phase 6 · 多服务器配置、直连与连接 UI 统一

[返回实施索引](ARCHITECTURE_PLAN.md#phase-index) · [主方案阶段说明](ARCHITECTURE_PLAN.md#phase-6) · [实施与验收边界](ARCHITECTURE_PLAN.md#implementation-rules)

支持保存多个 AstrBot 实例，同一时间仅连接和管理一个。沿用已有业务架构接入直连，将多服务器配置和首次连接迁移至现有 Cupertino 设计。

## 开工前

继续使用已完成的实例身份、认证隔离和 Repository。先读 [应用入口](../../../lib/app.dart)、[连接配置存储](../../../lib/core/storage/connection_store.dart)、[首次连接界面](../../../lib/screens/connection/connection_screen.dart)、[连接状态界面](../../../lib/screens/connection/connection_status.dart)、[Android 网络配置](../../../android/app/src/main/res/xml/network_security_config.xml) 和 [iOS Info.plist](../../../ios/Runner/Info.plist)。对应 [Issue #4](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/4)。

## 本次实施

- 在现有 SSH 之外接入 HTTPS 及受控网络 HTTP，通过统一直连通道处理局域网和用户自行建立的虚拟组网地址。
- 按实例执行证书或显式信任策略，处理平台网络限制和权限错误。明确服务器身份确认和不同通道复用会话、缓存的条件。
- 将已有单份连接配置及凭据迁移到多服务器存储，提供服务器列表、新建、编辑、删除及切换。切换时停止旧实例的通道、请求、订阅及同步，再恢复所选实例的凭据和缓存。删除实例按规则清理对应凭据和本地数据。本阶段范围为单活动实例。
- 统一首次连接、服务器配置、连接状态、错误反馈和主机指纹确认页面。WebUI 入口继续按实际来源边界管理。

## 交接

首次连接、服务器列表和详情、编辑、连接状态及 SSH 指纹确认共用现有 Cupertino 组件。原单服务器配置会自动迁移，沿用实例 ID、SSH 凭据、主机指纹、原生面板会话、缓存和首选回环端口。切换先停止旧通道、请求、流和同步，再读取目标实例的会话和缓存。未发送的聊天草稿按实例和账号保留在本次 App 进程中。

新配置使用独立实例 ID。修改名称或 SSH 登录凭据沿用原实例。变更远端目标、连接方式或证书信任策略时，确认后建立新身份。删除或替换实例会清理对应的凭据、指纹、缓存和草稿。清理遇到本机存储错误时会保留待清理记录，并在下次启动或回到前台时重试。

HTTPS 默认校验证书链和主机名。可为单个配置填写经可信渠道核对的叶证书 SHA-256 指纹作为显式信任依据。HTTP 直连仅接受用户确认过的私有 IP，包括 IPv4 私有网段、CGNAT 网段及 IPv6 ULA。直连使用根地址，通过无认证的面板初始化状态接口确认入口。原生 HTTP、SSE 与 WebSocket 共用实例的网络策略，认证请求不跟随重定向。

SSH WebUI 继续使用回环隧道。切换离开 SSH 实例或删除活动 SSH 实例会清除应用内 WebView 的站点数据。使用系统受信任证书的 HTTPS 通过外部浏览器打开 WebUI，浏览器独立管理登入状态。指纹信任的 HTTPS 和受控 HTTP 用于原生面板。

待人工验收包括旧版覆盖安装、跨实例切换及数据隔离、Android 和 iOS 局域网权限与明文访问、自签名证书与证书更换、SSE 和 WebSocket 重连、WebUI 来源与插件入口。iOS 声明局域网用途及本地网络 ATS 设置，Android WebView 明文策略保留回环限制。Dart 原生受控 HTTP 的设备兼容性须实际确认。相关平台参考见 [Flutter 网络策略](https://docs.flutter.dev/release/breaking-changes/network-policy-ios-android)、[Apple 本地网络 ATS 设置](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking)。

汇报实际改动、关联 Issue、已核对及待人工验收的内容。新对话只执行维护者指定的 Phase 或批次。
