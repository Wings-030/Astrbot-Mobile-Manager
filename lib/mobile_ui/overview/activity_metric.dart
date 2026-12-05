// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/activity_chart.dart';
import '../demo/demo_data.dart';

enum ActivityMetric {
  messages(
    '消息数量',
    '消息趋势',
    '条',
    ActivityChartStyle.line,
    CupertinoColors.systemBlue,
  ),
  tokens(
    'Token 消耗',
    'Token 趋势',
    'Token',
    ActivityChartStyle.bars,
    CupertinoColors.systemPurple,
  );

  const ActivityMetric(
    this.label,
    this.trendTitle,
    this.unit,
    this.style,
    this.color,
  );

  final String label;
  final String trendTitle;
  final String unit;
  final ActivityChartStyle style;
  final CupertinoDynamicColor color;

  int value(DemoActivity bucket) => switch (this) {
    messages => bucket.messages,
    tokens => bucket.tokens,
  };

  int total(List<DemoActivity> buckets) =>
      buckets.fold(0, (sum, bucket) => sum + value(bucket));

  String exact(int value) => '${_groupThousands(value)} $unit';

  String compact(int value) {
    if (this != tokens || value < 1000) return _groupThousands(value);
    final million = value >= 1000000;
    final magnitude = (value / (million ? 1000000 : 1000)).toStringAsFixed(1);
    return '${magnitude.replaceFirst(RegExp(r'\.0$'), '')}${million ? 'M' : 'K'}';
  }
}

String _groupThousands(int value) => '$value'.replaceAllMapped(
  RegExp(r'\d(?=(\d{3})+$)'),
  (match) => '${match[0]},',
);

String activityTime(DateTime instant, {required bool date}) {
  final local = instant.toUtc().add(demoTimeZone);
  if (date) return '${local.month} 月 ${local.day} 日';
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}
