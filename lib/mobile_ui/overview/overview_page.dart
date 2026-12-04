// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_data.dart';
import '../management/service_list_page.dart';
import 'activity_metric.dart';
import 'activity_summary.dart';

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
    ActivitySummary summary(ActivityMetric metric) => ActivitySummary(
      metric: metric,
      total: buckets.isEmpty ? null : metric.total(buckets),
      series: buckets.map(metric.value).toList(),
      onTap: () => onOpenTrend(metric),
    );
    return OverviewLayout(
      onOpenSettings: onOpenSettings,
      activityTitle: data.connected ? '今日活动' : '最近活动',
      servicesTitle: data.connected ? '服务状态' : '最后已知服务状态',
      statusCard: PreviewStatusCard(
        status: status,
        color: color,
        detail: _instanceDetail(),
      ),
      messages: summary(ActivityMetric.messages),
      tokens: summary(ActivityMetric.tokens),
      serviceRows: [
        for (final category in ServiceCategory.values)
          OverviewServiceRow(
            category: category,
            value: category == ServiceCategory.plugins && data.hasSnapshot
                ? '${data.enabledPlugins} 个'
                : category.summary(data),
            onTap: () => onOpenService(category),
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

class OverviewLayout extends StatelessWidget {
  const OverviewLayout({
    super.key,
    required this.onOpenSettings,
    required this.statusCard,
    required this.messages,
    required this.tokens,
    required this.serviceRows,
    this.activityTitle = '今日活动',
    this.servicesTitle = '服务状态',
    this.extraSections = const [],
  });

  final VoidCallback onOpenSettings;
  final Widget statusCard;
  final ActivitySummary messages;
  final ActivitySummary tokens;
  final List<Widget> serviceRows;
  final String activityTitle;
  final String servicesTitle;
  final List<Widget> extraSections;

  @override
  Widget build(BuildContext context) => PreviewPage(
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
      statusCard,
      _OverviewSection(
        title: activityTitle,
        child: ActivitySummaries(messages: messages, tokens: tokens),
      ),
      _OverviewSection(
        title: servicesTitle,
        child: PreviewSection(rows: serviceRows),
      ),
      ...extraSections,
    ],
  );
}

class OverviewServiceRow extends StatelessWidget {
  const OverviewServiceRow({
    super.key,
    required this.category,
    required this.value,
    required this.onTap,
  });

  final ServiceCategory category;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PreviewRow(
    label: category == ServiceCategory.plugins ? '已启用插件' : category.title,
    value: value,
    valueStyle: TextStyle(
      fontSize: 14,
      color: PreviewStyle.secondaryText(context),
    ),
    leading: ServiceIcon(category: category),
    onTap: onTap,
  );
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
