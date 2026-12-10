# Privacy / 隐私说明

## English

AstrBot Mobile Manager connects to the AstrBot servers you configure. It includes no advertising, analytics, telemetry, cloud accounts or synchronization service.

- SSH passwords, imported private keys, passphrases and saved SSH host fingerprints use iOS Keychain or Android Keystore-backed encrypted storage. Server names, addresses, ports, SSH usernames, authentication methods, manually confirmed HTTPS certificate fingerprints, the selected server, preferred loopback ports and appearance are kept in application preferences.
- The native tabs send login details, API requests and any files or live audio you choose to share to the selected AstrBot. SSH and HTTPS encrypt the connection from the device. If you explicitly configure private-network HTTP, the connection sends that data in cleartext. The app uses the microphone when you choose to speak.
- The native dashboard token and account name are stored with the server's trust identity in encrypted storage. Dashboard passwords and one-time codes are used during sign-in. The app caches overview metrics and may retain up to seven days of recent native WebChat pages. Chat cache pages are encrypted with a key in platform secure storage and scoped to the server and account. Unsent message text stays in memory. Signing out removes the saved token, chat cache key and cache. Removing a server also deletes its local profile, SSH credentials, fingerprint and drafts.
- Plugin page favorites and overview layout are saved in local app preferences by server and account. Favorites store plugin and page identifiers and display names. Signing back in restores the same account's preferences. Removing the server deletes its preferences.
- The embedded SSH WebUI manages its login in the system WebView. The app clears embedded site data when leaving an SSH instance for another server, changing its identity, resetting its host fingerprint or deleting the active SSH instance. Direct HTTPS WebUI with a system-trusted certificate opens in the external browser, which manages its own site data. AstrBot's speech and chat providers, the WebUI and installed plugins can make external requests according to the server's configuration.
- Downloads are staged in the app's temporary directory. Exported files remain at the destination you select. If you choose cloud storage in the system document picker, that provider handles the file. Links in About open the external browser.

## 简体中文

App 连接你配置的 AstrBot 服务器，不提供广告、统计、遥测、云端账户或同步。

- SSH 密码、私钥、口令和已保存的 SSH 主机指纹使用 iOS Keychain 或 Android Keystore 支持的加密存储。服务器名称、地址、端口、SSH 用户名、认证方式、手动确认的 HTTPS 证书指纹、当前服务器、首选回环端口及外观保存在普通配置中。
- 原生界面把登录信息、API 请求、你选定的文件和主动录制的语音发送到当前 AstrBot。SSH 和 HTTPS 会加密设备发出的连接。若你明确选择在私有网络上使用 HTTP，这些数据以明文传输。你选择开始说话时，App 才使用麦克风。
- 面板令牌、账号名和关联的服务器信任标识按实例保存在平台加密存储中。面板密码与动态验证码在登录时使用。设备缓存概览指标，并可保存最近七天内的部分原生 WebChat 记录。聊天缓存按实例和账号隔离，经加密后写入本机，密钥保存在平台加密存储中。未发送的消息文字保留在内存中。退出原生账号会清除对应令牌、聊天缓存密钥和缓存。删除服务器还会清除该服务器的本机配置、SSH 凭据、指纹和草稿。
- 插件页面收藏和概览布局按服务器与账号保存在本机应用配置中。收藏记录插件和页面的标识及显示名称。重新登录同一账号会恢复其设置，删除服务器会清除该服务器的设置。
- SSH 内嵌 WebUI 的登录数据由系统 WebView 保存。切换离开 SSH 实例、更换其身份、重置主机指纹或删除当前 SSH 实例时，App 会清除内嵌 WebView 的站点数据。使用系统受信任证书的 HTTPS WebUI 会打开外部浏览器，由浏览器管理其站点数据。语音与对话模型提供商、WebUI 和插件可以按服务器配置向外部服务发起请求。
- 下载文件暂存在 App 的临时目录。已导出的文件保留在你选定的位置。若你选择云盘，文件由对应的存储服务处理。点击关于页面中的链接会打开系统浏览器。
