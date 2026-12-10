# AstrBot Mobile Manager

[English](README.md) · [0.4.0 Beta 发布说明](docs/RELEASE_NOTES_0.4.0-beta.md#简体中文) · [下载安装包](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases)

AstrBot Mobile Manager 是独立开发的非官方 iOS 与 Android 客户端。它通过 SSH、HTTPS 或受控网络 HTTP，使用 AstrBot 官方 API 管理你已部署的 AstrBot。

## 界面预览

四张截图来自 iOS 真机深色模式。服务器地址和账号名已替换为示例值。

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/app-ios-overview.jpg" width="190" alt="概览页的运行状态、模型切换与今日活动"><br><sub>概览</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-configuration.jpg" width="190" alt="配置页的配置档案、接入与高级配置"><br><sub>配置</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-extensions.jpg" width="190" alt="扩展页的插件、AI 扩展及知识与自动化入口"><br><sub>扩展</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-more.jpg" width="190" alt="更多页的服务器、会话与系统维护入口"><br><sub>更多</sub></td>
  </tr>
</table>

## 功能

| 标签 | 可以做什么 |
| --- | --- |
| **概览** | 查看服务状态、CPU、内存、数据盘和活动趋势。选择要管理的配置档案，设置其对话模型及回退模型顺序。调整概览模块布局，打开常用插件和运行日志。 |
| **配置** | 管理配置档案、模型提供商、消息平台、人格、子代理、会话路由和系统配置。动态配置编辑器按组展示字段，支持按名称或键名搜索。 |
| **扩展** | 管理已安装插件、浏览插件市场，搜索、收藏、置顶和排序插件页面。管理 MCP、Skills、命令、工具、知识库和计划任务。 |
| **更多** | 切换服务器、管理账号，打开聊天、历史会话、分组、项目和工作区文件。管理备份、存储、更新与依赖，调整外观和「减少透明度」。 |

运行日志支持实时跟随、历史查询、搜索、级别筛选、展开堆栈、复制选中条目和导出脱敏 ZIP。原生聊天支持流式回复、停止生成、附件和实时语音。断线时，概览保留最近一次读数及其更新时间。

## 安装

| 平台 | 安装包 |
| --- | --- |
| **Android 7.0 及以上（API 24）** | 安装通用调试签名包 `app-debug.apk`。覆盖安装需要原签名一致且版本代码符合 Android 更新规则。 |
| **iOS 15 及以上** | `astrbot-mobile-unsigned.ipa` 可用 SideStore 或 Sideloadly 等工具签名后安装，也可通过 Xcode 配置签名并为设备构建。更改签名团队或 Bundle ID 可能影响已有 Keychain 数据的读取。 |

`v0.4.0-beta` 标签对应项目版本 `0.4.0-beta+4`。标签工作流在双端通过静态分析、测试与构建后，发布两个安装包和第三方声明。 [GitHub Releases](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases)

## 连接 AstrBot

1. 选择连接方式，确认手机可以访问相应地址。

   | 方式 | 填写内容 |
   | --- | --- |
   | **SSH** | 填写 SSH 主机、端口、用户名及密码或私钥。面板目标默认为 **SSH 服务器视角**的 `127.0.0.1:6185`。SSH 账号须允许本地 TCP 转发，OpenSSH 可检查 `AllowTcpForwarding` 和 `PermitOpen`。 |
   | **HTTPS** | 填写面板或反向代理根地址，如 `https://bot.example.com`。使用私有证书时，填入已独立核对的 SHA-256 证书指纹。 |
   | **受控网络 HTTP** | 填写私有 IP 地址，如 `http://192.168.1.10:6185`，并确认局域网或虚拟组网由你控制。 |

2. 点击 **保存并连接**。使用 SSH 时，向可信控制台或管理员核对 App 显示的 SHA-256 主机指纹。在 SSH 服务器执行 `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub -E sha256` 可查看 Ed25519 指纹。
3. 在 **概览** 登录 AstrBot 面板账号。账号启用了 TOTP 时，填写 6 位动态验证码。
4. 在 **更多 → 服务器** 新增、编辑、删除或切换服务器。SSH 主机密钥变化时，核对新指纹后再到服务器详情重置。固定指纹的 HTTPS 证书变化时，核对新指纹后编辑已保存的配置。

SSH 通过手机的 IPv4 回环端口转发面板请求，面板端口可继续仅在服务器侧开放。手机与 SSH 服务器之间由 SSH 加密。若 AstrBot 部署在另一台主机，SSH 服务器到面板的最后一段使用该网络的 HTTP 连接。

面板登录令牌按实例保存在加密存储中。App 回到前台会检查连接和面板会话，必要时重连。系统挂起 App 时，正在进行的流式传输可能中断。在 **更多 → 账号 → 退出登录** 可清除当前实例的原生登录。 [隐私说明](PRIVACY.md)

### 官方 WebUI 和插件页面

在 **更多** 打开官方 WebUI，或从 **扩展 → 插件页面** 查找插件自带的页面。SSH 通过同一隧道打开内嵌 WebUI，并单独登录网页。使用系统受信任证书的 HTTPS 会在系统浏览器打开 WebUI。固定证书指纹的 HTTPS 和受控网络 HTTP 支持原生面板。

内嵌 WebUI 的顶层导航限于当前隧道地址。部分插件页面依赖独立浏览器的能力。Android 内嵌 WebUI 每次可导出一个文件，上限为 256 MiB。

## 开发与构建

使用 **Flutter 3.50.1**（Dart **3.14**）。Android 构建需要 JDK 21、Android SDK 平台 35 和 36、Build Tools 36.0.0、NDK 28.2.13676358 和 CMake 3.22.1。iOS 构建需要 macOS 和 Xcode。

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
flutter build apk --debug --no-pub -t lib/main.dart
```

Android APK 输出到 `build/app/outputs/flutter-apk/app-debug.apk`。如需运行 SSH 回环集成测试，先安装 Paramiko 5.1.0，再将环境变量 `ASTRBOT_SSH_TEST` 设为 `1` 后运行测试。

```sh
flutter precache --ios
flutter build ios --release --no-codesign --no-pub -t lib/main.dart
python3 tool/package_ipa.py build/ios/iphoneos/Runner.app build/astrbot-mobile-unsigned.ipa
```

如需在 GitHub Actions 构建双端安装包，可在所需分支手动运行 **Mobile build and release**，再下载工作流产物。双端 Test Preview Build 同样使用 Live 入口 `lib/main.dart`。**UI Preview Build** 使用 `lib/main_preview.dart` 和离线样例数据。

## 兼容性

- SDK 固定适配 AstrBot v4.30.3。可用的管理动作取决于服务器版本、账号权限和已安装的插件。 [AstrBot 对应源码](https://github.com/AstrBotDevs/AstrBot/tree/4942cf36c7f00f369486e58caff35780250d9b9f)
- 原生界面使用简体中文。WebUI 的语言与外观由 AstrBot 控制。
- 可保存多个服务器配置，同时使用一个活动连接。
- 代码级检查、Android 受控验证及待测的设备和服务端场景见 UI/UX V2 记录。 [开发与验收记录](docs/archive/ui-ux-v2/README.md)

## 开源许可与上游

项目采用 [AGPL-3.0-or-later](LICENSE)。分发二进制时请同时提供完整的对应源码、构建说明、许可证和[第三方声明](THIRD_PARTY_NOTICES.md)。

本项目使用 AstrBot 官方 API，启动图标来自 AstrBot Desktop。 [AstrBot](https://github.com/AstrBotDevs/AstrBot) · [官方网站](https://astrbot.app/) · [上游最终用户许可协议](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md) · [上游项目声明](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md) · [图标来源](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9)
