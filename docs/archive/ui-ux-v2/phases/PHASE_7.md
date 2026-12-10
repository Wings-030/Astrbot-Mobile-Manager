# UI/UX V2 Phase 7 · 视觉打磨与最终整合

2026-12-10 以 `17605d5` 为基线。验收沿用「概览、配置、扩展、更多」四标签，运行日志从概览直达。同轮复测已合入基线的连接恢复修复。 [GitHub #13](https://github.com/Wings-030/Astrbot-Mobile-Manager/issues/13)

## 模拟器实操发现与修复

| 实操发现 | 修复 |
| --- | --- |
| 概览的档案与模型每行都分成两层，运行日志和收藏被推向底栏。Demo 能按模型名搜索，选项和保存后的概览却显示样例记录编号。窄屏大字时键盘会把搜索结果推到首屏外。 | 短值与字段名同排，窄屏和大字号上下排列。Demo 在选择页和概览使用可读模型名，保存仍按模型 ID。选择页使用紧凑标题，给键盘上方留出更多空间。 |
| 日志页的大标题和常驻导出按钮占用正文。导出同时存在于选项菜单。 | 改用紧凑标题，导出集中到「日志选项」。暂停或选择时显示该操作所需的底部按钮。 |
| 扩展的「插件工作台」分组只有「插件页面」一行。工作台内连续多行名为「检查清单」，真正区分它们的是位置次要的插件名。 | 合并插件入口组。工作台和收藏以插件名为主、页面名为辅，重名时显示标识，收藏菜单带上插件上下文。 |
| 浮动栏下方的列表文字出现重影，Android 三键导航区域透出正文。 | 降低导航折射和阴影，增强底色。Android 系统导航安全区以页面背景覆盖，保留系统的三键导航对比度保护。收敛分组标题和行右侧数值的样式。 |
| 连接中和 SSH 指纹验证页的普通文字继承了红字黄下划线的缺省样式，指纹确认按钮被推到首屏外。 | 在 Live 应用外层提供跟随主题的 Cupertino 默认文字样式。重装后，指纹和确认按钮在同一屏可见。 |

## Android 整合验证

使用 API 35 模拟器，通过 ADB 点按、输入、滚动和切换前后台，并用 UIAutomator 检查页面状态。安装并运行 `lib/main_preview.dart` 的 Demo APK 和 `lib/main.dart` 的 Live APK。受控面板模拟 AstrBot 4.30.3 接口，连接方式包括 HTTP、固定证书指纹的 HTTPS 和仓库的 Paramiko SSH 转发 fixture。认证、配置写入、指纹和日志数据均为样例。

| 验证范围 | 实际操作与结果 |
| --- | --- |
| 导航与概览 | 四标签及切换保留页面栈。概览一次点按进入运行日志，点击对话模型进入选择页。受控概览展示实时统计、主机指标以及部分读取失败。资源监控详情显示进程 CPU、驻留内存和 Python 活跃线程。 [迁移清单](../MIGRATION.md) |
| 模型与配置 | Demo 搜索、选择后保存。Live 档案详情能进入分组编辑器。受控接口拒绝一次保存，选择留在页内，重试后回读仅 `default` 的 `provider_id` 变化，备用档案、重试次数和未知字段保留。 |
| 日志 | 实操滚动暂停、恢复跟随、级别筛选、展开多行堆栈、关闭换行并横向滚动、选中条目并复制。Live 读取历史并接收 SSE，断线后回到原控制台继续接收。选项菜单调用导出接口并携带 `redact=true`，Android 系统选择器保存 ZIP 后拉取并检查了样例内容。 |
| 插件 | 搜索同一插件的独立页面，收藏、置顶并在概览看到对应入口。SSH 内嵌 WebView 打开指定页面，返回保留工作台搜索，重开同地址保留网页输入。 |
| 连接表单与认证 | 操作首次 HTTP 配置及确认、SSH 新增和高级端口、面板登录和系统键盘。将测试 SSH 服务公钥的 SHA-256 与设备显示值比对，确认后进入登录页。 |
| 会话和手势 | Demo 最近会话进入编辑并全选，取消批量删除。长按打开操作菜单，左滑单条会话后确认删除，从列表边缘滑动返回更多。 |
| 异常与权限 | 切换 Demo 无数据、部分异常和断线场景。受控面板延迟、403 和无效响应进入相应状态，列表下拉重新请求。HTTP 断线时日志页保留历史。 |
| 主题、键盘与屏幕 | 在 420 × 910 和 320 × 650 逻辑像素的模拟器视口验收。小屏使用 1.4 倍系统字号，弹出键盘后仍能直接点按首条匹配的模型并保存。检查系统浅深色、应用内减少透明度、Android 系统安全区及横屏日志和菜单。系统浅色与应用深色组合时，Android 三键栏沿用系统的高对比配色。 |

### #13 连接恢复

| 场景 | 实际操作与结果 |
| --- | --- |
| HTTP 建连未完成时离开 | 将测试探测延迟 25 秒，在「正在连接」时按 Home。恢复面板正常响应后回到应用，新的探测完成并进入登录页。 |
| HTTP 已登录，后台期间面板不可用 | 在日志页按 Home，面板探测返回 503。回前台可见连接中断，历史保留。恢复面板后再次返回应用，面板会话和 SSE 恢复，无需重新登录。 |
| SSH 已登录，后台期间隧道断开 | 在日志页按 Home，由测试 SSH 端关闭连接。约 47 秒后返回应用，原日志页恢复订阅，服务端记录新的面板认证验证与 SSE 请求。 |
| HTTPS 已登录，后台期间面板探测失败 | 使用自签测试证书的已核对指纹登录。后台期间将探测设为 503，回前台观察断线。恢复面板响应后，保持应用在前台等待自动重连，认证与 SSE 随之恢复。 |
| 主动断开 | 从 SSH 服务器详情断开，按 Home 后再次回到应用。详情显示「已断开」和手动连接按钮。 |

### 模拟器截图

截图来自已安装运行的 Android APK。窄屏键盘为 320 × 650，横屏为 650 × 320，均使用 1.4 倍字号。其余截图为 420 × 910。

| 页面与数据来源 | 截图 |
| --- | --- |
| Demo 概览 | [基线浅色](../screenshots/phase-7/demo-overview-baseline.png) · [浅色复验](../screenshots/phase-7/demo-overview-light.png) · [深色复验](../screenshots/phase-7/demo-overview-dark.png) |
| Demo 一级导航 | [配置浅色](../screenshots/phase-7/demo-config-light.png) · [扩展深色](../screenshots/phase-7/demo-ext-dark.png) · [更多浅色](../screenshots/phase-7/demo-more-light.png) |
| Demo 日志 | [基线浅色](../screenshots/phase-7/demo-log-baseline.png) · [复验深色](../screenshots/phase-7/demo-log-dark.png) · [小屏横置](../screenshots/phase-7/demo-log-landscape.png) |
| Demo 快捷模型和插件 | [窄屏深色键盘](../screenshots/phase-7/demo-model-narrow-ime.png) · [工作台基线浅色](../screenshots/phase-7/demo-workbench-baseline.png) · [工作台复验浅色](../screenshots/phase-7/demo-workbench-light.png) |
| Demo 断线 | [深色缓存](../screenshots/phase-7/demo-offline-cache.png) |
| 受控 SSH | [指纹基线浅色](../screenshots/phase-7/live-ssh-fingerprint-baseline.png) · [指纹复验浅色](../screenshots/phase-7/live-ssh-fingerprint-light.png) · [插件 WebView 浅色](../screenshots/phase-7/live-plugin-webview-light.png) · [回前台日志恢复浅色](../screenshots/phase-7/live-ssh-log-recovered.png) |
| 受控 HTTPS | [回前台断线浅色](../screenshots/phase-7/live-https-log-offline.png) · [会话与日志恢复浅色](../screenshots/phase-7/live-https-log-recovered.png) |

## 代码级验证

- `ASTRBOT_SSH_TEST=1 flutter test --no-pub` 通过 98 项，含受控 SSH 用例。
- `dart analyze` 无错误或警告，报告 420 条信息级提示。
- Live 和 Demo 的 Android Debug APK 均构建成功。

## 仍需验证

- iOS 真机的玻璃材质及减少透明度联动、键盘和安全区、系统文件选择器、滑动返回和会话手势。
- iOS 真机锁屏或长时间后台后的 SSH、HTTP 和 HTTPS 恢复，以及真实 AstrBot 的重新登录和 SSE 行为。
- 真实 AstrBot 的插件 WebUI、系统受信证书 HTTPS 的浏览器交接、会话路由生效、插件及账号权限差异。独立日志全屏、异常聚合和设备长时间性能测量仍待跟进。
