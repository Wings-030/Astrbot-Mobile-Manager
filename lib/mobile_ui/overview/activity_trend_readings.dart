// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart' show DashboardPoint;
import '../components/activity_chart.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import 'activity_metric.dart';

class ActivityTrendReadings extends StatelessWidget {
  const ActivityTrendReadings({
    super.key,
    required this.metric,
    required this.points,
    required this.selected,
    required this.onSelect,
    required this.formatTime,
    required this.rangeLabel,
    required this.detailsTitle,
    this.newestFirst = false,
  });

  final ActivityMetric metric;
  final List<DashboardPoint> points;
  final int selected;
  final ValueChanged<int> onSelect;
  final String Function(DateTime) formatTime;
  final String rangeLabel;
  final String detailsTitle;
  final bool newestFirst;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const PreviewSection(rows: [PreviewRow(label: '暂无活动数据')]);
    }
    final active = points[selected];
    final total = metric.exact(
      points.fold(0, (sum, point) => sum + point.value),
    );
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
                  '$rangeLabel累计',
                  style: TextStyle(color: PreviewStyle.secondaryText(context)),
                ),
                const SizedBox(height: 4),
                Text(
                  total,
                  key: const ValueKey('activity-total'),
                  style: const TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    '${formatTime(active.at)} · ${metric.exact(active.value)}',
                    key: const ValueKey('activity-selection'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 132,
                  child: ActivityChart(
                    key: const ValueKey('trend-chart'),
                    values: points.map((point) => point.value).toList(),
                    color: metric.color.resolveFrom(context),
                    style: metric.style,
                    summary:
                        '${metric.label}$rangeLabel趋势，共 ${points.length} 个时段，合计 $total。下方可逐项查看。',
                    selectedIndex: selected,
                    onSelect: onSelect,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: PreviewStyle.sectionGap),
        PreviewSection(
          title: detailsTitle,
          rows: [
            for (var row = 0; row < points.length; row++)
              _row(newestFirst ? points.length - 1 - row : row),
          ],
        ),
      ],
    );
  }

  Widget _row(int index) => PreviewRow(
    label: formatTime(points[index].at),
    value: metric.exact(points[index].value),
    selected: selected == index,
    onTap: () => onSelect(index),
  );
}
