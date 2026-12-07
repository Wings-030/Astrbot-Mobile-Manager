# UI/UX V2 Phase 3 · 日志控制台重构

前置为 Phase 2 已提交及用户已确认一级页面方向。处理 [#12](../ISSUES.md)，交付[连续日志交互](../DESIGN.md#日志控制台)。

## 实施计划

- [ ] 替换逐条卡片布局，使用等宽连续文本、级别着色、完整正文及多行堆栈。时间正序，最新在底部。保留按需查看详情。
- [ ] 默认跟随，用户向上浏览旧日志时暂停，支持恢复和回到底部。校验筛选、数据追加与缓冲裁剪后的滚动位置。
- [ ] 将搜索、级别、时间范围、导出和显示设置收进工具栏。支持选择复制、字号、换行／横向滚动及独立控制台主题。保留连接状态、重读及错误反馈。
- [ ] 延续统一历史与实时订阅、续接、去重、重连、100ms 合并通知、生命周期和服务端脱敏诊断包。评估由 500 条提高至约 5000 条和字节预算，保留惰性渲染。普通文本导出若有交付，单独处理敏感内容和界面说明。
- [ ] 加入高密度、多行和堆栈 Demo 样例。按实际数据能力处理 Trace，按实现情况记录横屏和全屏。异常聚合、配置联动及 AI 诊断留待后续需求。

源码入口为 [`log_page.dart`](../../../lib/mobile_ui/overview/log_page.dart)、[`live_log_page.dart`](../../../lib/mobile_ui/overview/live_log_page.dart)、[`live_log_repository.dart`](../../../lib/data/overview/live_log_repository.dart)、[`log_repository.dart`](../../../lib/data/overview/log_repository.dart)、[`demo_log_repository.dart`](../../../lib/mobile_ui/demo/demo_log_repository.dart)。

## 验收与交付

按[验收标准](../ACCEPTANCE.md#阶段清单)验证连续阅读与控件、排序和缓冲、跟随及滚动稳定。记录容量选择依据、浅深色截图和 Live SSE、重连、导出的独立验证结果，提交后等待 Phase 4 指令。
