# AstrBot Mobile Manager

[English](README.md) · [v0.3.0-beta](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases/tag/v0.3.0-beta) · AGPL-3.0-or-later

AstrBot Mobile Manager 是一个独立的非官方社区客户端，通过 SSH、HTTPS 或受控网络 HTTP，在 iOS 与 Android 上使用原生界面和 AstrBot 官方 API 管理已部署的 AstrBot。

使用 SSH 时，客户端连接已有的 SSH 服务，在手机回环地址建立端口转发，再通过隧道调用 AstrBot HTTP API。面板端口可以继续仅在服务器侧开放。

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

登录后可查看 CPU、内存、磁盘、服务状态和活动趋势。「编辑」可调整模块显隐及顺序，收藏的插件页面可从「常用插件」直达。断线时保留最近一次读数及时间。日志页支持历史查询、筛选和实时接收。

### 会话

搜索近期及历史会话，管理分组、项目、工作区文件和附件。原生聊天支持 SSE 流式回复、停止生成及实时语音。

### 管理

可编辑消息平台、模型提供商和配置档案，管理插件及其市场源，以及路由、命令、工具、人格、子代理、知识库、计划任务、MCP、Skills 和文转图。可用操作取决于服务端版本。

在「扩展 → 插件页面」可搜索、收藏、置顶和排序独立插件 WebUI 页面。

### 设置

可切换已保存的服务器，管理面板账号和 API Key。系统与维护提供运行信息、备份与恢复、存储、更新和依赖管理。外观可跟随系统、选择浅色或深色、减少透明度及查看材质对照。

### WebUI 兼容入口

SSH 连接可通过同一隧道打开内嵌 WebUI，由系统 WebView 管理登录状态。使用系统受信任证书的 HTTPS 在系统浏览器中打开 WebUI。指纹信任的 HTTPS 和受控 HTTP 用于原生面板。

## 服务器要求

- 使用 SSH 时，手机需能访问 SSH 端口，SSH 账户需允许本地 TCP 转发。OpenSSH 用户可检查 `AllowTcpForwarding` 和 `PermitOpen`。默认目标是 **SSH 服务器视角**的 `127.0.0.1:6185`。
- 使用直连时，手机需能访问所配置的面板或反向代理。
- 请通过 AstrBot 的正常初始化流程设置强密码，按需要启用 TOTP。面板账号密码与 6 位动态验证码在客户端的登录页填写。

## 使用

1. 选择连接方式。SSH 需要主机、端口、用户名和密码或私钥。HTTPS 填写面板根地址，如 `https://bot.example.com`。局域网或虚拟组网 HTTP 填写私有 IP 地址，如 `http://192.168.1.10:6185`，并确认网络由你控制。
2. 使用 SSH 时，填写 AstrBot 的目标地址和端口。点击 **保存并连接**。
3. 使用 SSH 时，与服务器控制台或管理员核对 App 显示的 SHA-256 主机指纹。在 SSH 服务器上运行 `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub -E sha256` 可以查看 Ed25519 指纹。使用私有 HTTPS 证书时，可在表单中填入经核对的 SHA-256 证书指纹。
4. 连接成功后在 **概览** 登录 AstrBot 面板账号，按需输入动态验证码。在 **设置 → 服务器** 可新增、编辑、删除或切换服务器。
5. SSH 主机密钥变化时，先核对新指纹，再打开对应服务器详情并选择 **重置 SSH 主机指纹**。私有 HTTPS 证书变化时，核对后编辑对应配置中的 SHA-256 证书指纹。

原生面板令牌保存在加密存储中。重连或重启 App 后，同一实例可以恢复仍有效的登录。通过 **设置 → 账号 → 退出登录** 可以清除该实例的原生登录凭据。 [隐私说明](PRIVACY.md)

## 隧道与会话

```text
App → 127.0.0.1:<手机本地端口> → SSH 本地端口转发 → AstrBot HTTP API / WebUI
```

首次连接由操作系统分配可用端口。App 仅监听 IPv4 回环地址，每个本地 TCP 连接使用独立的 SSH direct-tcpip 通道。HTTP、SSE 和 WebView 请求共用同一条 SSH 连接。

App 优先复用可用的本地端口。本地端口变化时，原生登录仍跟随同一 AstrBot 实例。切换实例后使用该实例自己的登录凭据。App 回到前台时检查 SSH 和面板会话，必要时恢复连接。系统挂起 App 时，正在进行的流式回复可能中断。

手机与 SSH 服务器之间的通信经过 SSH 加密。若 AstrBot 部署在另一台主机，SSH 服务器到该主机的最后一段遵循该网络的 HTTP 安全条件。

## 安装

- **Android 7.0 及以上（API 24）** — 发布页提供通用调试包 `app-debug.apk`。使用调试签名，覆盖安装需要签名一致且版本号符合 Android 的更新规则。
- **iOS 15 及以上** — 发布页提供未签名 `astrbot-mobile-unsigned.ipa`，安装前可用 SideStore 或 Sideloadly 等工具签名。也可以打开 Xcode 工程配置签名后为设备构建。更改签名团队或 Bundle ID 可能影响已有 Keychain 数据的读取。

`v0.3.0-beta` 标签对应项目版本 `0.3.0-beta+3`。标签工作流在双端通过静态分析、测试和构建后，将两个安装包及第三方声明发布为仓库最新版。 [发布说明与已知问题](docs/RELEASE_NOTES_0.3.0-beta.md)

手动构建时，打开 **Actions → Mobile build and release → Run workflow**，选定分支，运行完成后从 **Artifacts** 下载两个安装包。

**Actions → UI Preview Build** 使用 `lib/main_preview.dart` 和内存样例数据。双端 Test Preview Build 以及正式发布工作流使用 `lib/main.dart` 连接真实 AstrBot。

## 开发与构建

UI/UX V2 的总体设计、阶段计划和验收标准见 [UI/UX V2 开发文档](docs/ui-ux-v2/README.md)。

使用 **Flutter 3.50.1**（Dart 3.14）。Android 需要 JDK 21、Android SDK 平台 35 和 36、Build Tools 36.0.0、NDK 28.2.13676358 和 CMake 3.22.1。iOS 构建需要 macOS 和 Xcode。GitHub Actions 使用同一 Flutter 版本及锁定依赖。

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub --no-fatal-infos
flutter test
flutter build apk --release --split-per-abi
```

Android APK 输出在 `build/app/outputs/flutter-apk/`。ARM64 手机使用 `app-arm64-v8a-release.apk`。iOS 构建在 macOS 上执行，Flutter 通过 Swift Package Manager 解析插件依赖。

```sh
flutter precache --ios
flutter build ios --release --no-codesign
python3 tool/package_ipa.py build/ios/iphoneos/Runner.app build/astrbot-mobile-unsigned.ipa
```

### SSH 集成测试

默认 `flutter test` 跳过 SSH 集成测试。如需运行，先安装 Paramiko 5.1.0，并将环境变量 `ASTRBOT_SSH_TEST` 设为 `1`。

## 已知限制

- SDK 固定适配 AstrBot v4.30.3。旧版本可能缺少部分接口，动态插件页面通过官方 WebUI 打开。详见 [API 兼容与验收记录](docs/archive/architecture-refactor/PHASE_7.md#api-与兼容性)。
- 原生界面使用简体中文，WebUI 的语言和外观由 AstrBot 控制。
- 可保存多个服务器配置，同时使用一个活动连接。

## 使用范围与上游

客户端一次连接一个 AstrBot 实例。内嵌 WebUI 的顶层页面限于当前隧道地址，Android 一次可导出一个最多 256 MiB 的文件。个别插件页面可能依赖独立浏览器中的额外能力。

上游项目和文档包括 [AstrBot](https://github.com/AstrBotDevs/AstrBot)、[AstrBot Desktop](https://github.com/AstrBotDevs/AstrBot-desktop)、[AstrBot 官方网站](https://astrbot.app/)、[官方最终用户许可协议](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md)与[项目声明](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md)。本项目为独立开发的社区客户端。API 固定适配 [AstrBot v4.30.3](https://github.com/AstrBotDevs/AstrBot/tree/4942cf36c7f00f369486e58caff35780250d9b9f)，启动图标来自 [AstrBot Desktop 32b0e69](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9)。

## 开源许可

项目采用 [AGPL-3.0-or-later](LICENSE) 开源许可。分发二进制时请同时提供完整的对应源代码、构建流程、[许可证](LICENSE)和[第三方声明](THIRD_PARTY_NOTICES.md)。另见[隐私说明](PRIVACY.md)。
