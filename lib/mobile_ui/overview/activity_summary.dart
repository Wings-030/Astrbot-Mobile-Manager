// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/activity_chart.dart';
import '../components/preview_style.dart';
import 'activity_metric.dart';

class ActivitySummaries extends StatelessWidget {
  const ActivitySummaries({
    super.key,
    required this.messages,
    required this.tokens,
  });

  final ActivitySummary messages;
  final ActivitySummary tokens;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final large = MediaQuery.textScalerOf(context).scale(17) >= 23;
      if (large || constraints.maxWidth < 326) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [messages, const SizedBox(height: 12), tokens],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: messages),
          const SizedBox(width: 12),
          Expanded(child: tokens),
        ],
      );
    },
  );
}

class ActivitySummary extends StatelessWidget {
  const ActivitySummary({
    super.key,
    required this.metric,
    required this.total,
    required this.series,
    this.detail,
    this.onTap,
  });

  final ActivityMetric metric;
  final int? total;
  final List<int> series;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tone = metric.color.resolveFrom(context);
    final label = CupertinoColors.label.resolveFrom(context);
    final value = total;
    final tap = onTap;
    final labelParts = [
      metric.label,
      if (value == null) '暂无数据' else metric.exact(value),
      ?detail,
      if (tap != null) '查看趋势',
    ];
    final card = DecoratedBox(
      decoration: PreviewStyle.cardDecoration(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              metric.label,
              style: TextStyle(
                color: Color.lerp(tone, label, 0.20),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value == null ? '暂无数据' : metric.compact(value),
              style: TextStyle(
                color: label,
                fontWeight: FontWeight.w700,
                fontSize: value == null ? 20 : 29,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (detail case final String description)
              Text(
                description,
                style: TextStyle(
                  color: PreviewStyle.secondaryText(context),
                  fontSize: 13,
                ),
              ),
            if (series.isNotEmpty) ...[
              const SizedBox(height: 4),
              SizedBox(
                height: 45,
                child: ActivityChart(
                  values: series,
                  style: metric.style,
                  color: tone,
                  summary: metric.label,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      button: tap != null,
      onTap: tap,
      label: labelParts.join('，'),
      excludeSemantics: true,
      child: tap == null
          ? card
          : CupertinoButton(
              key: ValueKey('activity-${metric.name}'),
              padding: EdgeInsets.zero,
              onPressed: tap,
              child: card,
            ),
    );
  }
}
