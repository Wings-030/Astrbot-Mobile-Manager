// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_log_repository.dart';
import '../demo/demo_management.dart';
import '../demo/demo_store.dart';
import '../overview/activity_metric.dart';
import '../overview/activity_trend_page.dart';
import '../overview/log_page.dart';
import 'managed_form.dart' show ManagedSwitch;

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
    pushPreviewPage(
      context,
      title: '日志',
      builder: (_) => LogPage(
        repository: DemoLogRepository(store),
        onAdvance: () => store.advance(const Duration(minutes: 1)),
        onOpenTrace: (context, id) => _openTrace(context, store.management, id),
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
