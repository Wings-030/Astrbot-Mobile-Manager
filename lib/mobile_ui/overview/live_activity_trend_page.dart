// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/activity_chart.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'activity_metric.dart';

class LiveActivityTrendPage extends StatefulWidget {
  const LiveActivityTrendPage({
    super.key,
    required this.session,
    required this.metric,
  });

  final DashboardSession session;
  final ActivityMetric metric;

  @override
  State<LiveActivityTrendPage> createState() => _LiveActivityTrendPageState();
}

class _LiveActivityTrendPageState extends State<LiveActivityTrendPage> {
  bool _weekly = false;
  int? _selected;
  late Future<List<DashboardPoint>> _data = _fetch();

  Future<List<DashboardPoint>> _fetch() async => widget.session.api.fetchTrend(
    tokens: widget.metric == ActivityMetric.tokens,
    weekly: _weekly,
  );

  void _reload() => setState(() {
    _selected = null;
    _data = _fetch();
  });

  void _selectRange(bool? value) {
    if (value == null || value == _weekly) return;
    PreviewStyle.selectionFeedback();
    _weekly = value;
    _reload();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.metric.trendTitle,
    sections: [
      CupertinoSlidingSegmentedControl<bool>(
        groupValue: _weekly,
        onValueChanged: _selectRange,
        children: const {
          false: Padding(padding: EdgeInsets.all(12), child: Text('近 24 小时')),
          true: Padding(padding: EdgeInsets.all(12), child: Text('近 7 天')),
        },
      ),
      DashboardData(
        future: _data,
        onRetry: _reload,
        builder: (context, points) {
          if (points.isEmpty) {
            return const PreviewSection(rows: [PreviewRow(label: '暂无活动数据')]);
          }
          final metric = widget.metric;
          final selected = _selected ?? points.length - 1;
          String time(DashboardPoint point) {
            final local = point.at.toLocal();
            return '${local.month}/${local.day} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: PreviewStyle.cardDecoration(context),
                child: Padding(
                  padding: const EdgeInsets.all(PreviewStyle.pageInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metric.exact(
                          points.fold(0, (sum, point) => sum + point.value),
                        ),
                        style: const TextStyle(
                          fontSize: 29,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '${time(points[selected])} · ${metric.exact(points[selected].value)}',
                        ),
                      ),
                      SizedBox(
                        height: 132,
                        child: ActivityChart(
                          values: points.map((point) => point.value).toList(),
                          style: metric.style,
                          color: metric.color.resolveFrom(context),
                          summary: '${metric.label}，共 ${points.length} 个时段',
                          selectedIndex: selected,
                          onSelect: (index) =>
                              setState(() => _selected = index),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PreviewSection(
                title: '分时明细 · 本机时区',
                rows: [
                  for (var i = points.length - 1; i >= 0; i--)
                    PreviewRow(
                      label: time(points[i]),
                      value: metric.exact(points[i].value),
                      selected: selected == i,
                      onTap: () => setState(() => _selected = i),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    ],
  );
}
