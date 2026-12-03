// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/activity_chart.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_data.dart';
import '../management/service_list_page.dart';
import 'activity_metric.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({
    super.key,
    required this.data,
    required this.onOpenSettings,
    required this.onOpenTrend,
    required this.onOpenService,
  });

  final DemoSnapshot data;
  final VoidCallback onOpenSettings;
  final ValueChanged<ActivityMetric> onOpenTrend;
  final ValueChanged<ServiceCategory> onOpenService;

  @override
  Widget build(BuildContext context) {
    final (status, color) = switch ((data.connected, data.hasServiceFailures)) {
      (false, _) => ('连接中断', CupertinoColors.systemRed),
      (true, true) => ('部分服务异常', CupertinoColors.systemOrange),
      (true, false) => ('AstrBot 正常运行', CupertinoColors.systemGreen),
    };
    final buckets = data.activityBuckets(DemoActivityRange.day);
    return PreviewPage(
      title: '概览',
      trailing: Semantics(
        label: '打开设置',
        child: CupertinoButton(
          key: const ValueKey('overview-settings'),
          onPressed: onOpenSettings,
          padding: EdgeInsets.zero,
          minimumSize: Size.square(PreviewStyle.targetSize),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
            ),
            child: SizedBox.square(
              dimension: 34,
              child: Icon(
                CupertinoIcons.gear,
                size: 18,
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ),
        ),
      ),
      sections: [
        PreviewStatusCard(
          status: status,
          color: color,
          detail: _instanceDetail(),
        ),
        _OverviewSection(
          title: data.connected ? '今日活动' : '最近活动',
          child: LayoutBuilder(
            builder: (context, constraints) {
              final large = MediaQuery.textScalerOf(context).scale(17) >= 23;
              final cards = [
                for (final metric in ActivityMetric.values)
                  _MetricCard(
                    metric: metric,
                    buckets: buckets,
                    onTap: () => onOpenTrend(metric),
                  ),
              ];
              if (large || constraints.maxWidth < 326) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cards.first,
                    const SizedBox(height: 12),
                    cards.last,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: cards.first),
                  const SizedBox(width: 12),
                  Expanded(child: cards.last),
                ],
              );
            },
          ),
        ),
        _OverviewSection(
          title: data.connected ? '服务状态' : '最后已知服务状态',
          child: PreviewSection(
            rows: [
              for (final category in ServiceCategory.values)
                PreviewRow(
                  label: category == ServiceCategory.plugins
                      ? '已启用插件'
                      : category.title,
                  value: category == ServiceCategory.plugins && data.hasSnapshot
                      ? '${data.enabledPlugins} 个'
                      : category.summary(data),
                  valueStyle: TextStyle(
                    fontSize: 14,
                    color: PreviewStyle.secondaryText(context),
                  ),
                  leading: ServiceIcon(category: category),
                  onTap: () => onOpenService(category),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _instanceDetail() {
    if (data.connected) {
      final uptime = data.observedAt.difference(data.startedAt);
      return '香港服务器 · 已运行 ${uptime.inDays} 天 ${uptime.inHours % 24} 小时';
    }
    final updated = data.lastUpdated;
    if (updated == null) return '香港服务器 · 最后更新时间暂无数据';
    final clock = activityTime(updated, date: false);
    final updatedDay = activityTime(updated, date: true);
    final currentDay = activityTime(data.now, date: true);
    return '香港服务器 · 最后更新 ${updatedDay == currentDay ? clock : '$updatedDay $clock'}';
  }
}

class _OverviewSection extends StatelessWidget {
  const _OverviewSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 8),
      child,
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.metric,
    required this.buckets,
    required this.onTap,
  });

  final ActivityMetric metric;
  final List<DemoActivity> buckets;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = metric.color.resolveFrom(context);
    final headline = Color.lerp(
      tone,
      CupertinoColors.label.resolveFrom(context),
      0.20,
    )!;
    final total = metric.total(buckets);
    final hasData = buckets.isNotEmpty;
    return Semantics(
      button: true,
      onTap: onTap,
      label: hasData
          ? '${metric.label}，${metric.exact(total)}，查看趋势'
          : '${metric.label}，暂无数据，查看趋势',
      excludeSemantics: true,
      child: CupertinoButton(
        key: ValueKey('activity-${metric.name}'),
        padding: EdgeInsets.zero,
        onPressed: onTap,
        child: DecoratedBox(
          decoration: PreviewStyle.cardDecoration(context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  metric.label,
                  style: TextStyle(
                    color: headline,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hasData ? metric.compact(total) : '暂无数据',
                  style: TextStyle(
                    color: CupertinoColors.label.resolveFrom(context),
                    fontWeight: FontWeight.w700,
                    fontSize: hasData ? 29 : 20,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (hasData) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 45,
                    child: ActivityChart(
                      values: buckets.map(metric.value).toList(),
                      style: metric.style,
                      color: tone,
                      summary: metric.label,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
