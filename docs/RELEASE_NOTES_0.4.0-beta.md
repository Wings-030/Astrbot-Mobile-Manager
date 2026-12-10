# AstrBot Mobile Manager v0.4.0-beta

[简体中文](#简体中文) · [English](#english)

## 简体中文

### 更新内容

- **四标签导航。** 日常管理分到「概览、配置、扩展、更多」。概览直达运行日志、模型和常用插件，配置与扩展各有独立入口。管理列表支持下拉刷新，详情修改后按需更新。
- **配置与模型。** 概览可切换当前查看的配置档案，直接设置对话模型和有顺序的回退模型。动态配置编辑器支持字段分组、翻译和搜索。
- **插件页面。** 在「扩展 → 插件页面」搜索插件自带的 WebUI 页面，收藏、置顶或排序。常用插件可显示在概览，收藏和概览布局按实例与账号保存在本机。
- **运行日志。** 可查看历史、搜索和筛选级别，跟随实时日志或滚动暂停，展开堆栈并复制选中条目。脱敏诊断 ZIP 支持按时间导出和中途取消，单次下载上限为 256 MiB，总时限为 5 分钟。
- **连接与会话。** 统一 SSH、HTTPS 和受控 HTTP 表单。回到前台时检查 AstrBot API 和面板会话，必要时恢复连接。SSH 内嵌 WebUI 随原生账号切换或退出清理会话。近期会话支持下拉刷新、编辑多选和删除确认。
- **外观。** 调整了悬浮导航、窄屏模型选择和日志布局。「减少透明度」会保存在本机，下次启动仍有效。

### 安装与兼容性

项目版本为 `0.4.0-beta+4`，SDK 对应 AstrBot v4.30.3。

- **Android 7.0 及以上**使用调试签名的通用 `app-debug.apk`，版本代码为 `4`。
- **iOS 15 及以上**使用需自行签名的 `astrbot-mobile-unsigned.ipa`，系统包版本为 `0.4.0`，构建号为 `4`。
- 第三方声明随安装包发布。 [GitHub Releases](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases)

### 测试范围

V2 已在 Android 模拟器和受控 AstrBot 接口验证导航、模型切换、日志及连接恢复。iOS 真机的长时间后台恢复、文件选择器和手势，以及真实 AstrBot 插件和旧版服务端的兼容性仍需验证。 [V2 验收记录](https://github.com/Wings-030/Astrbot-Mobile-Manager/blob/b944948b376866915f89772bc6474dd1c0260669/docs/ui-ux-v2/phases/PHASE_7.md)

## English

### What's new

- **Four-tab navigation.** Overview, Configuration, Extensions, and More give logs, models, and favorite plugins a direct path from Overview. Management lists support pull to refresh and update after changes in detail views where needed.
- **Configuration and models.** Switch the configuration profile shown on Overview and set its chat model or ordered fallback models. The dynamic configuration editor groups and translates fields and supports search.
- **Plugin pages.** Search for plugin-defined WebUI pages under Extensions → Plugin Pages. Favorite, pin, or reorder them and open favorites from Overview. Favorites and the overview layout are stored locally for each instance and account.
- **Log console.** Browse history, search, filter by level, follow or pause live logs, expand stack traces, and copy selected entries. Redacted ZIP exports can be filtered by time and canceled. Each archive download is limited to 256 MiB and five minutes.
- **Connections and conversations.** SSH, HTTPS, and private-network HTTP share the same form layout. Returning to the foreground checks the AstrBot API and dashboard session and reconnects as needed. Embedded WebUI session data is cleared on native account switches and sign-out. Recent conversations support pull to refresh, multi-select, and delete confirmation.
- **Appearance.** The floating navigation, narrow-screen model picker, and log layout have been refined. The reduced transparency setting is saved locally across app restarts.

### Installation and compatibility

Project version `0.4.0-beta+4` targets AstrBot v4.30.3.

- **Android 7.0 or later** uses the universal debug-signed `app-debug.apk` with version code `4`.
- **iOS 15 or later** uses `astrbot-mobile-unsigned.ipa`, which requires your own signing. Its bundle version is `0.4.0`, build `4`.
- Third-party notices accompany the packages. [GitHub Releases](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases)

### Verification scope

V2 navigation, model switching, logs, and reconnection were tested on an Android emulator with controlled AstrBot endpoints. Long background recovery, file pickers, and gestures on physical iOS devices, as well as compatibility with real AstrBot plugins and older servers, remain to be verified. [V2 verification record](https://github.com/Wings-030/Astrbot-Mobile-Manager/blob/b944948b376866915f89772bc6474dd1c0260669/docs/ui-ux-v2/phases/PHASE_7.md)
