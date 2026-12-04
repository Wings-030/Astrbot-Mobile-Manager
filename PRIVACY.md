# Privacy / 隐私说明

## English

AstrBot Mobile Manager uses the SSH server and WebUI you configure. It includes no advertising, analytics, telemetry, cloud accounts or synchronization service.

- SSH passwords, imported private keys, passphrases and saved host fingerprints are stored using iOS Keychain or Android Keystore-backed encrypted storage. The configured host, ports, SSH username, authentication method, theme and preferred loopback port are kept in application preferences.
- AstrBot's WebUI sign-in data can persist in the system WebView's site storage. The app clears cookies, local storage and caches when the configured dashboard identity changes. **Settings → Clear local connection data** removes saved SSH data and native dashboard credentials and clears WebView sign-in data. An exported file remains at the destination you selected.
- The native tabs send dashboard login details and API requests to the configured AstrBot over SSH. The native dashboard token, account name and associated SSH host fingerprint are kept in encrypted storage for each instance. The app uses these credentials to resume a valid native session after a disconnect or restart. Signing out of the native dashboard removes the saved token for that instance. Dashboard passwords and one-time codes are used during sign-in. Native page data is held in memory.
- The WebUI handles uploads. The page and its plugins can send requests to external services according to their implementation and your AstrBot configuration.
- Downloads are staged in the app's temporary directory before you select where to save them. If you choose cloud storage in the system document picker, that provider handles the file.
- Tapping a link in About opens your external browser.

## 简体中文

App 不提供广告、统计、遥测、云端账户或同步。SSH 密码、私钥、口令和主机指纹保存在 iOS Keychain 或 Android Keystore 支持的加密存储中。主机、端口、用户名、认证方式、主题与优先复用的回环端口保存在普通配置中。

WebUI 的登录数据由系统 WebView 保存。修改服务器目标时，App 清除 WebView 的 Cookie、本地存储和缓存。**设置 → 清除本机连接数据**删除 SSH 配置、凭据、主机指纹、原生面板凭据和 WebUI 登录数据。已导出的文件保留在你选定的位置。

原生界面通过 SSH 向配置的 AstrBot 发送面板登录信息和 API 请求。面板令牌、账号名和关联的 SSH 主机指纹按实例保存在加密存储中，用于在断开连接或重启 App 后恢复同一实例的有效会话。退出原生面板账号时清除该实例的本机令牌。面板密码与动态验证码仅在登录时使用。原生页面读取的数据保存在内存中。

上传由 WebUI 处理。页面和插件可以按其实现及 AstrBot 服务器配置向外部服务发起请求。

下载文件暂存在 App 的临时目录，随后由系统文件选择器保存到你选定的位置。如果你在文件选择器中选择云盘，文件由对应的存储服务处理。点击关于页面中的链接会打开系统浏览器。
