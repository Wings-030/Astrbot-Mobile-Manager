# AstrBot Mobile Manager 0.3.0

## 简体中文

- 可保存多个 AstrBot 实例，在设置中切换当前连接。支持 SSH、HTTPS，以及私有 IP 上的局域网或虚拟组网 HTTP。原单服务器配置会自动迁移。
- 原生面板会恢复仍然有效的登录和上次同步的概览。概览加入 CPU、内存和磁盘监控，日志页可查看历史、筛选和接收实时日志。
- 原生会话支持历史、分组、项目、工作区文件、附件和实时语音。SSE 聊天会在服务端支持时恢复中断的运行。
- 原生管理支持编辑平台及模型配置、安装和管理插件，以及维护知识库、MCP、Skills、计划任务、备份及更新。
- 动态插件页面继续通过官方 WebUI 打开。SSH 使用应用内 WebView，采用系统信任证书的 HTTPS 使用系统浏览器。离线预览仍可单独构建。

固定适配目标为 AstrBot v4.30.3。Android 安装包为调试签名 APK，iOS 安装包为需要自行签名的 IPA。请随安装包查看第三方声明。

## English

- Save multiple AstrBot servers and switch the active connection in Settings. Connect over SSH, HTTPS, or HTTP to private IP addresses on a LAN or overlay network. Existing single-server profiles migrate automatically.
- The native dashboard restores valid sessions and the last synced overview. The overview adds CPU, memory, and disk monitoring. Logs include history, filters, and a live stream.
- Native conversations cover history, groups, projects, workspace files, attachments, and live voice. Interrupted SSE chat runs can resume when the server supports it.
- Manage platform and model configuration, install and update plugins, and maintain knowledge bases, MCP, Skills, scheduled jobs, backups, and updates in the native app.
- Dynamic plugin pages open in the official WebUI. SSH uses the embedded WebView, while HTTPS with a system-trusted certificate uses the browser. The offline preview remains available as a separate build.

The integration targets AstrBot v4.30.3. Android ships as a debug-signed APK. The iOS IPA requires your own signing. See the third-party notices distributed with the packages.
