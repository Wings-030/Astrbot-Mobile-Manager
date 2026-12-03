// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_management.dart';
import '../demo/demo_store.dart';
import '../overview/activity_metric.dart';
import '../overview/activity_trend_page.dart';
import 'managed_form.dart';

Future<void> openManagedStatistics(BuildContext context, DemoStore store) =>
    pushPreviewPage(
      context,
      title: '统计',
      builder: (context) => PreviewPage(
        title: '统计',
        sections: [
          PreviewSection(
            rows: [
              for (final metric in ActivityMetric.values)
                PreviewRow(
                  label: metric.label,
                  onTap: () => pushPreviewPage(
                    context,
                    title: metric.trendTitle,
                    builder: (_) => ListenableBuilder(
                      listenable: store,
                      builder: (context, _) => ActivityTrendPage(
                        metric: metric,
                        data: store.snapshot,
                        allowFiltering: true,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

Future<void> openManagedLogs(BuildContext context, DemoStore store) =>
    pushPreviewPage(context, title: '日志', builder: (_) => _ManagedLogs(store));

class _ManagedLogs extends StatefulWidget {
  const _ManagedLogs(this.store);
  final DemoStore store;

  @override
  State<_ManagedLogs> createState() => _ManagedLogsState();
}

class _ManagedLogsState extends State<_ManagedLogs> {
  String _query = '';
  String _level = '全部';
  int _period = 0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final store = widget.store.management;
      final begin = widget.store.now.subtract(Duration(minutes: _period));
      final items = store.logs
          .where(
            (entry) =>
                (_period == 0 || !entry.at.isBefore(begin)) &&
                (_level == '全部' || entry.level == _level) &&
                '${entry.source} ${entry.message}'.toLowerCase().contains(
                  _query.trim().toLowerCase(),
                ),
          )
          .toList();
      const periods = {0: '全部时间', 5: '近 5 分钟', 15: '近 15 分钟'};
      return PreviewPage(
        title: '日志',
        sections: [
          CupertinoSearchTextField(
            key: const ValueKey('log-search'),
            padding: const EdgeInsets.all(PreviewStyle.pageInset - 2),
            placeholder: '搜索日志',
            onChanged: (text) => setState(() => _query = text),
          ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '级别',
                value: _level,
                onTap: () async {
                  final level = await chatOptions(context, '日志级别', {
                    for (final level in ['全部', ...demoLogLevels]) level: level,
                  });
                  if (level != null && mounted) setState(() => _level = level);
                },
              ),
              PreviewRow(
                label: '时间范围',
                value: periods[_period],
                onTap: () async {
                  final period = await chatOptions(context, '时间范围', periods);
                  if (period != null && mounted) {
                    setState(() => _period = period);
                  }
                },
              ),
              PreviewRow(
                label: '推进 1 分钟',
                detail: '查看下一批样例事件',
                onTap: () => widget.store.advance(const Duration(minutes: 1)),
              ),
              PreviewRow(
                label: '导出日志',
                onTap: () => openChatDocument(
                  context,
                  '日志导出',
                  [
                    '时间范围：${periods[_period]}',
                    '级别：$_level',
                    if (_query.trim().isNotEmpty) '搜索：${_query.trim()}',
                    '',
                    for (final row in items)
                      '${activityTime(row.at, date: true)} ${activityTime(row.at, date: false)} [${row.level}] ${row.source} · ${row.message}',
                  ].join('\n'),
                ),
              ),
            ],
          ),
          PreviewSection(
            title: '${items.length} 条日志',
            rows: [
              if (items.isEmpty) const PreviewRow(label: '没有匹配的日志'),
              for (final item in items)
                PreviewRow(
                  key: ValueKey(item.id),
                  label: item.message,
                  detail:
                      '${activityTime(item.at, date: false)} · ${item.source}',
                  value: item.level,
                  valueStyle: item.level == 'ERROR'
                      ? const TextStyle(color: CupertinoColors.systemRed)
                      : null,
                  onTap: () => _openLog(context, store, item),
                ),
            ],
          ),
        ],
      );
    },
  );
}

Future<void> _openLog(
  BuildContext context,
  DemoManagementStore store,
  ManagedLog entry,
) => pushPreviewPage(
  context,
  title: '日志详情',
  builder: (context) => PreviewPage(
    title: '日志详情',
    sections: [
      PreviewSection(
        rows: [
          ManagedFeedback(entry.message),
          PreviewRow(label: '级别', value: entry.level),
          PreviewRow(label: '来源', value: entry.source),
          if (entry.trace case final id?)
            PreviewRow(
              label: '查看 Trace',
              onTap: () => _openTrace(context, store, id),
            ),
        ],
      ),
    ],
  ),
);

Future<void> openManagedTraces(
  BuildContext context,
  DemoManagementStore store,
) => pushPreviewPage(
  context,
  title: 'Trace',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => PreviewPage(
      title: 'Trace',
      sections: [
        PreviewSection(
          rows: [
            ManagedSwitch(
              label: '采集 Trace',
              value: store.traceEnabled,
              onChanged: store.connected ? store.setTraceEnabled : null,
            ),
          ],
        ),
        PreviewSection(
          title: '调用记录',
          rows: [
            if (store.traces.isEmpty) const PreviewRow(label: '暂无调用记录'),
            for (final trace in store.traces)
              PreviewRow(
                label: trace.name,
                value: trace.failed ? '失败' : '完成',
                onTap: () => _openTrace(context, store, trace.id),
              ),
          ],
        ),
      ],
    ),
  ),
);

Future<void> _openTrace(
  BuildContext context,
  DemoManagementStore store,
  int id,
) => pushPreviewPage(
  context,
  title: 'Trace 详情',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final trace = store.trace(id);
      return PreviewPage(
        title: 'Trace 详情',
        sections: [
          PreviewSection(
            rows: [
              if (trace == null)
                const PreviewRow(label: '记录已移除')
              else ...[
                PreviewRow(
                  label: trace.name,
                  value: trace.failed ? '失败' : '完成',
                ),
                PreviewRow(
                  label: '耗时',
                  value:
                      '${trace.spans.fold<int>(0, (sum, span) => sum + span.ms)} ms',
                ),
              ],
            ],
          ),
          if (trace != null)
            PreviewSection(
              title: '调用链',
              rows: [
                for (final span in trace.spans)
                  PreviewRow(
                    label: span.name,
                    detail: span.detail,
                    value: '${span.ms} ms',
                    onTap: () => openChatDocument(
                      context,
                      span.name,
                      '${span.detail}\n${span.ms} ms',
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  ),
);
