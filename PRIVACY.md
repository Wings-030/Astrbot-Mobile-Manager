# Privacy / 隐私说明

## English

AstrBot Mobile Manager uses the SSH server and WebUI you configure. It includes no advertising, analytics, telemetry, cloud accounts or synchronization service.

- SSH passwords, imported private keys, passphrases and saved host fingerprints are stored using iOS Keychain or Android Keystore-backed encrypted storage. The configured host, ports, SSH username, authentication method, theme and preferred loopback port are kept in application preferences.
- AstrBot's WebUI sign-in data can persist in the system WebView's site storage. The app clears cookies, local storage and caches when the configured dashboard identity changes. **Settings → Clear local connection data** removes saved SSH data and native dashboard credentials and clears WebView sign-in data. An exported file remains at the destination you selected.
- The native tabs send dashboard login details and API requests to the configured AstrBot over SSH. The native dashboard token, account name and associated SSH host fingerprint are kept in encrypted storage for each instance. Dashboard passwords and one-time codes are used during sign-in. The app caches overview metrics and may retain up to seven days of recent native WebChat pages on the device. Chat cache pages are encrypted with a key in the platform's secure storage and scoped to the instance and account. Signing out removes the saved token and chat cache key and clears that instance's cache. Unsent message text is held in memory.
- Both the native app and WebUI can send files you select to your configured AstrBot. Live voice uses the microphone after you choose to speak and sends that audio to the configured AstrBot over SSH. AstrBot's speech and chat providers, the WebUI and installed plugins can make external requests according to the server's configuration.
- Downloads are staged in the app's temporary directory before you select where to save them. If you choose cloud storage in the system document picker, that provider handles the file.
- Tapping a link in About opens your external browser.

## 简体中文

App 不提供广告、统计、遥测、云端账户或同步。SSH 密码、私钥、口令和主机指纹保存在 iOS Keychain 或 Android Keystore 支持的加密存储中。主机、端口、用户名、认证方式、主题与优先复用的回环端口保存在普通配置中。

WebUI 的登录数据由系统 WebView 保存。修改服务器目标时，App 清除 WebView 的 Cookie、本地存储和缓存。**设置 → 清除本机连接数据**删除 SSH 配置、凭据、主机指纹、原生面板凭据和 WebUI 登录数据。已导出的文件保留在你选定的位置。

原生界面通过 SSH 向配置的 AstrBot 发送面板登录信息和 API 请求。面板令牌、账号名和关联的 SSH 主机指纹按实例保存在平台加密存储中。面板密码与动态验证码仅在登录时使用。设备缓存概览指标，并允许在当前实例与账号仍有权限时读取最近七天内保存的部分原生 WebChat 记录。聊天缓存经加密后写入本机，密钥保存在平台加密存储中。退出原生账号时清除对应令牌、聊天缓存密钥和实例缓存。未发送的消息文字保留在内存中。

原生界面和 WebUI 均可把你选定的文件上传到配置的 AstrBot。实时语音在你选择开始说话后使用麦克风，并通过 SSH 将语音发给配置的 AstrBot。语音与对话模型提供商、WebUI 和插件可以按服务器配置向外部服务发起请求。

下载文件暂存在 App 的临时目录，随后由系统文件选择器保存到你选定的位置。如果你在文件选择器中选择云盘，文件由对应的存储服务处理。点击关于页面中的链接会打开系统浏览器。
