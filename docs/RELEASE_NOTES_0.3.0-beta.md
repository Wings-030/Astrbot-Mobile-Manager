# AstrBot Mobile Manager v0.3.0-beta

## 简体中文

### 本次更新

- **完整原生管理。** 在 App 内配置消息平台、模型提供商与模型源、配置档案和会话路由，安装及更新插件，管理人格、子代理、知识库、MCP、Skills 和计划任务。系统维护支持备份与恢复、更新及依赖管理。
- **自动重连与会话恢复。** 连接中断或 App 回到前台时，客户端会尝试恢复通道与仍然有效的面板登录。恢复后按需刷新数据和重新订阅日志。服务端支持时可续接中断的 SSE 聊天运行。
- **多服务器与直连。** 可保存多个 AstrBot 实例，并在设置中切换当前连接。支持 SSH、HTTPS，以及私有 IP 上的局域网或虚拟组网 HTTP。原单服务器配置会自动迁移，凭据与缓存按实例隔离。
- **本地缓存。** 冷启动和断线时可查看上次同步的概览数据。近期原生聊天记录按实例和账号加密缓存，未发送的草稿在当前 App 进程内保留。
- **系统监控与实时日志。** 概览显示 CPU、内存和磁盘用量。日志页支持历史查询、搜索、级别筛选和 SSE 实时订阅，并在服务端保留日志的范围内补接断线期间的记录。
- **原生会话与 WebUI 兼容。** 会话页支持历史、分组、项目、工作区文件、附件和实时语音。动态插件页面由官方 WebUI 打开，SSH 使用内嵌 WebView，使用系统受信任证书的 HTTPS 通过系统浏览器打开。

### 已知问题

Beta 阶段将继续优化功能和交互体验。以下问题已纳入后续迭代。

- 管理资源列表的「刷新」与业务条目混排，容易被当成资源。 [#7](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/7)
- iOS 服务器连接表单的部分字段标签样式异常，表单布局也有待统一。 [#8](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/8)
- 点击部分管理条目（如模型、版本日志）可能只刷新列表，详情页未打开。 [#9](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/9)
- 会话列表的批量选择和删除操作与会话混排，编辑交互有待改进。 [#10](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/10)
- 动态配置编辑器可能显示原始翻译键，部分嵌套字段缺少清晰分组。 [#11](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/11)

### 安装与兼容性

项目版本为 `0.3.0-beta+3`，固定适配 AstrBot v4.30.3。Android 提供调试签名的 `app-debug.apk`。iOS 提供需要自行签名的 `astrbot-mobile-unsigned.ipa`，系统包版本为 `0.3.0`，构建号为 `3`。第三方声明随安装包发布。

---

## English

### What's new

- **Full native management.** Configure messaging platforms, model providers and model sources, profiles, and conversation routes. Install and update plugins, and manage personas, sub-agents, knowledge bases, MCP, Skills, and scheduled jobs. System maintenance covers backup and restore, updates, and dependency management.
- **Automatic reconnection and session recovery.** The app tries to restore the connection and any still-valid dashboard session after a disconnect or on return to the foreground. It refreshes data and resubscribes to logs as needed. Interrupted SSE chat runs can resume when supported by the server.
- **Multiple servers and direct connections.** Save multiple AstrBot instances and switch the active connection in Settings. Connect over SSH, HTTPS, or HTTP to private IP addresses on a LAN or overlay network. Existing single-server profiles migrate automatically. Credentials and caches are stored separately for each instance.
- **Local caching.** The last synced overview remains available on cold start and during a disconnect. Recent native chat records are cached with encryption and scoped to the instance and account. Unsent drafts are retained for the current app session.
- **System monitoring and live logs.** See CPU, memory, and disk usage in Overview. Browse, search, and filter log history or subscribe to live logs over SSE. Reconnection can catch up on entries still retained by the server.
- **Native conversations and WebUI compatibility.** Conversations covers history, groups, projects, workspace files, attachments, and live voice. Dynamic plugin pages open in the official WebUI. SSH uses the embedded WebView, and HTTPS with a system-trusted certificate opens in the browser.

### Known issues

Feature and interaction improvements will continue throughout the beta. The following issues are scheduled for follow-up.

- Refresh appears alongside resource rows in management lists and can be mistaken for a resource. [#7](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/7)
- Some iOS server form labels display incorrectly, and the form layout is inconsistent. [#8](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/8)
- Tapping some management entries, such as models and changelog items, may refresh the list without opening the details. [#9](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/9)
- Bulk selection and deletion controls appear alongside conversation rows, making editing less clear. [#10](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/10)
- The dynamic configuration editor may display untranslated keys and flatten nested fields. [#11](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/11)

### Installation and compatibility

The project version is `0.3.0-beta+3` and targets AstrBot v4.30.3. Android ships as the debug-signed `app-debug.apk`. The `astrbot-mobile-unsigned.ipa` requires your own signing and reports iOS bundle version `0.3.0`, build `3`. Third-party notices accompany the packages.
