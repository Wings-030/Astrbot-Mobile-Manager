# UI/UX V2 Phase 1 · 公共组件与导航基础修复

前置为最新 `main` 及本目录归档。处理 [#7、#9](../ISSUES.md)，范围限于管理列表的通用刷新和异步导航。

## 实施计划

- [x] 在隔离 Widget 测试中复现普通和分页列表的异步导航失败，改用列表页面的 `BuildContext`，并将操作加载指示器放到导航栏。
- [x] 只读详情返回时保留列表、筛选与页码。影响列表的写入以及结果未知的操作触发重新读取，详情返回后合并刷新。消息平台、模型和已安装插件的相关写入同时更新概览。
- [x] 普通与分页列表使用 Cupertino 下拉刷新，短列表与空列表也可下拉。分页刷新读取当前页，筛选变化时回到第一页，末页失效时回退到最近的有效页。分页控件留在独立区域。
- [x] 保留现有四标签及业务页面结构。

源码入口为 [`live_admin_widgets.dart`](../../../lib/mobile_ui/management/live_admin_widgets.dart)、[`live_admin_pagination.dart`](../../../lib/mobile_ui/management/live_admin_pagination.dart)、[`live_core_management_page.dart`](../../../lib/mobile_ui/management/live_core_management_page.dart) 和 [`live_maintenance_page.dart`](../../../lib/mobile_ui/settings/live_maintenance_page.dart)。

## 验收与交付

### 复现和实现

- #7 的原始报告来自 `25bedd8` 的 iOS 真机。基线 `bdf865f` 仍把「刷新」放在普通资源行内，并让分页的页码行承担刷新。修复后，消息平台、模型、插件等普通列表，以及备份、Trace、知识库等分页列表，均可在原页面下拉刷新。
- #9 的原始报告也来自 `25bedd8` 的 iOS 真机。以 `bdf865f` 的两类共享组件复跑受控延迟读取时，忙碌指示器插入后，数据构建器的上下文被卸载，导致异步回调跳过导航。普通列表随后还触发了 `setState` 回调返回 `Future` 的断言。修复后，条目从所属页面进入详情，读取失败仍显示反馈，按需重新读取列表数据。

### 验证结果

| 范围 | 结果 |
| --- | --- |
| 受控 Widget 测试 | 6 个用例通过。覆盖两类列表的延迟导航、模型详情与 AstrBot 更新日志的正式业务入口、只读返回、取消删除、写入后刷新、结果未知、详情读取失败后重试、两类空列表下拉、分页筛选、同页刷新、末页回退和断线快照。 |
| 相关单测与静态分析 | 33 个测试通过，包含上述 6 个用例。Dart 静态分析通过，保留仓库的信息级 lint 提示。 |
| Demo 应用、Android、iOS 与真实 Live | 应用运行、模拟器和真机操作、真实服务端联调待验证。#7、#9 的现场复现及回归以实际设备和连接环境为准。 |

受控测试使用内存数据和 SDK 回包，未启动目标应用。验收场景见[阶段清单](../ACCEPTANCE.md#阶段清单)，回归用例见 [live_admin_lists_test.dart](../../../test/live_admin_lists_test.dart)。
