# AstrBot Mobile Manager

[English](README.md) · v0.2.0-alpha.1 · AGPL-3.0-or-later

AstrBot Mobile Manager 是一个独立的非官方社区客户端，通过 SSH 隧道和 AstrBot 官方 API 在 iOS 与 Android 上管理已部署的 AstrBot。界面用 Flutter 的 Cupertino 组件重写，不再是嵌在浏览器里的网页。

手机连接服务器已有的 SSH 服务，客户端在本机建立端口转发，再通过这条隧道调用 AstrBot 的 HTTP API。无需修改 AstrBot 服务端，无需把 WebUI 端口暴露到公网，也无需域名、HTTPS 反向代理、VPN 或额外进程。

## 界面示例

四张截图来自 iOS 真机，服务器 IP 与账号已脱敏。

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/app-ios-overview.png" width="200" alt="概览页"><br><sub>概览</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-conversations.png" width="200" alt="会话页"><br><sub>会话</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-management.png" width="200" alt="管理页"><br><sub>管理</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-settings.png" width="200" alt="设置页"><br><sub>设置</sub></td>
  </tr>
</table>

底部为 Liquid Glass 风格的悬浮导航栏，四个模块在同一层切换。

## 功能模块

### 概览

登录后显示服务器运行状态与今日活动：消息数量、Token 消耗各带一张 24 小时走势图，点开可看日/周趋势。下方列出消息平台、模型提供商、插件的运行与启用数量，以及今日活跃会话。SSH 断开时保留上次已知数据并标注更新时间。

### 会话

支持查找会话、新建对话、查看最近会话与历史会话、浏览项目和工作区文本。进入会话后可以发送文本消息、接收 SSE 流式回复、中途停止生成，也能重命名和删除会话。

### 管理

可以查看平台、提供商、插件等资源列表，并对支持的项目执行启停。资源页覆盖配置文件、会话映射、人格、子代理、知识库、计划任务、文转图模板、插件市场、命令、工具、MCP、Skills、日志、Trace 和备份。能读取的内容取决于服务端暴露的 API。

### 设置

外观支持跟随系统、浅色、深色，可减少透明度并对比材质效果。显示 SSH 连接状态与面板账号，可退出登录。系统与维护中提供运行信息、服务器备份和重启实例。"打开 WebUI" 可切回原来的 WebUI 入口。

### WebUI 兼容入口

原有 WebUI 作为兼容入口保留在同一个外壳里，遇到附件上传、实时语音、插件动态页面或尚未适配的高级配置时可以切过去继续用。两边共用同一条 SSH 隧道，断开连接时一并清理。

## 服务器要求

- 手机必须能够访问服务器的 SSH 端口。SSH 账户必须允许向目标进行本地 TCP 转发。OpenSSH 用户可检查适用于该账户的 `AllowTcpForwarding` 和 `PermitOpen` 设置。
- SSH 服务器必须能访问 AstrBot 的 HTTP 服务。默认目标是 **SSH 服务器视角**的 `127.0.0.1:6185`。Docker 部署可以用 `127.0.0.1:6185:6185` 把端口只映射到宿主机回环地址。
- 请通过 AstrBot 的正常初始化流程设置强密码，按需要启用 TOTP。面板账号密码与 6 位动态验证码在客户端的登录页填写。

## 使用

1. 填写 SSH 主机、端口和用户名。选择密码认证，或导入 OpenSSH 或受支持的 PEM 私钥并填写口令。
2. 填写 AstrBot 的目标地址和端口，点击 **保存并连接**。
3. 将 App 显示的 SHA256 主机指纹与服务器控制台或管理员提供的指纹核对。在 SSH 服务器上运行 `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub -E sha256` 可以查看 Ed25519 指纹。其他算法需选择相应的主机公钥文件。
4. 连接成功后进入 **概览** 并登录 AstrBot 面板账号，服务端启用双重验证时输入 6 位动态验证码。App 支持一份连接配置。
5. 发现主机指纹变化时，先通过可信渠道确认新指纹。确认是服务器更换了密钥，再进入 **设置 → 重置主机指纹**，重新连接并确认。

面板令牌只保存在当前连接的内存中，断开连接、退出账号或关闭 App 时清除。

## 隧道与会话

```text
App → 127.0.0.1:<手机本地端口> → SSH 本地端口转发 → AstrBot HTTP API / WebUI
```

首次连接由操作系统分配可用端口。App 仅监听 IPv4 回环地址，每个本地 TCP 连接使用独立的 SSH direct-tcpip 通道。HTTP、SSE 和 WebView 请求共用同一条 SSH 连接。

自动重连时保留本地监听端口。手动断开或重启后也会优先复用之前的端口。如果端口被占用或更换了目标服务器，可能需要重新登录。App 回到前台时检查 SSH 会话，必要时恢复连接。系统挂起 App 时，正在进行的流式回复可能中断。

手机与 SSH 服务器之间的通信经过 SSH 加密。若 AstrBot 部署在另一台主机，SSH 服务器到该主机的最后一段遵循该网络的 HTTP 安全条件。

## 安装

- **Android 7.0 及以上（API 24）** — 发布页提供通用调试包 `app-debug.apk`。使用调试签名，覆盖安装需要签名一致且版本号符合 Android 的更新规则。
- **iOS 15 及以上** — 发布页提供未签名 `astrbot-mobile-unsigned.ipa`，安装前可用 SideStore 或 Sideloadly 等工具签名。也可以打开 Xcode 工程配置签名后为设备构建。更改签名团队或 Bundle ID 可能影响已有 Keychain 数据的读取。

推送 `v0.2.0-alpha.1` 这类版本标签后，双端均通过静态分析、测试和构建，工作流会创建该标签对应的 GitHub Release 并上传两个安装包。也可以用 `gh workflow run mobile-release.yml --ref v0.2.0-alpha.1` 为已有版本标签手动触发。

手动构建时，打开 **Actions → Mobile build and release → Run workflow**，选定分支，运行完成后从 **Artifacts** 下载两个安装包。

离线界面演示与真实 API 客户端是分开的：**Actions → UI Preview Build** 或本地 `flutter run -t lib/main_preview.dart` 只跑内置样例数据，不连接服务器。

## 开发与构建

使用 **Flutter 3.50.1**（Dart 3.14）。Android 需要 JDK 21、Android SDK 平台 35 和 36、Build Tools 36.0.0、NDK 28.2.13676358 和 CMake 3.22.1。iOS 构建需要 macOS 和 Xcode。GitHub Actions 使用同一 Flutter 版本及锁定依赖。

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Android APK 输出在 `build/app/outputs/flutter-apk/`。ARM64 手机使用 `app-arm64-v8a-release.apk`。iOS 构建在 macOS 上执行，Flutter 通过 Swift Package Manager 解析插件依赖。

```sh
flutter precache --ios
flutter build ios --release --no-codesign
python3 tool/package_ipa.py build/ios/iphoneos/Runner.app build/astrbot-mobile-unsigned.ipa
```

### 验证状态

Windows 上的 `flutter analyze` 与 `flutter test` 通过，包含 SSH 夹具与 API 请求、SSE 流解析的用例。四张截图来自 iOS 真机，覆盖四个主页面。附件上传、实时语音、插件动态页面仍依赖 WebUI。Alpha 版本尚未覆盖 AstrBot API 的全部端点，未适配的操作用 WebUI 完成。

默认 `flutter test` 跳过 SSH 集成测试。如需运行，先安装 Paramiko 5.1.0，并将环境变量 `ASTRBOT_SSH_TEST` 设为 `1`。

## 已知限制

- 这是 `0.2.0-alpha.1` 预览版，接口覆盖随 AstrBot 版本变化，部分资源页可能读不到数据或提示不支持。
- 目前界面只有简体中文，WebUI 的语言与外观仍由 AstrBot 控制。
- 客户端实现的是官方 HTTP API 的一个子集，管理操作只对已验证的端点开放。
- 一次只保存一份连接配置，也只连接一个 AstrBot 实例。

## 初版范围与上游

客户端面向单个 AstrBot 实例。内嵌 WebUI 的顶层页面限于当前隧道地址，Android 一次可导出一个最多 256 MiB 的文件。个别插件页面可能依赖独立浏览器中的额外能力。

上游项目和文档包括 [AstrBot](https://github.com/AstrBotDevs/AstrBot)、[AstrBot Desktop](https://github.com/AstrBotDevs/AstrBot-desktop)、[AstrBot 官方网站](https://astrbot.app/)、[官方最终用户许可协议](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md)与[项目声明](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md)。本项目为独立开发的社区客户端，与 AstrBotDevs 无关。开发时核对的上游版本为 [AstrBot f37e158](https://github.com/AstrBotDevs/AstrBot/tree/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce)与 [AstrBot Desktop 32b0e69](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9)。

## 开源许可

项目采用 [AGPL-3.0-or-later](LICENSE) 开源许可。分发二进制时请同时提供完整的对应源代码、构建流程、[许可证](LICENSE)和[第三方声明](THIRD_PARTY_NOTICES.md)。另见[隐私说明](PRIVACY.md)。
