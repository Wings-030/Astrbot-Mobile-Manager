// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../../data/overview/overview_repository.dart';
import '../management/service_list_page.dart';
import 'activity_metric.dart';
import 'activity_summary.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({
    super.key,
    required this.repository,
    required this.instanceLabel,
    required this.onOpenSettings,
    this.onOpenTrend,
    this.onOpenService,
    this.extraSections = const [],
  });

  final OverviewRepository repository;
  final String instanceLabel;
  final VoidCallback onOpenSettings;
  final ValueChanged<ActivityMetric>? onOpenTrend;
  final ValueChanged<ServiceCategory>? onOpenService;
  final List<Widget> extraSections;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: repository,
    builder: (context, _) {
      final state = repository.state;
      final data = state.data;
      final stale = !state.online || state.cached;
      final (status, color) = switch (state) {
        OverviewState(online: false) => ('连接中断', CupertinoColors.systemRed),
        OverviewState(problem: _?) => ('读取失败', CupertinoColors.systemOrange),
        OverviewState(data: null) => ('正在读取服务器数据', CupertinoColors.systemGrey),
        OverviewState(cached: true) => (
          '上次同步的数据',
          CupertinoColors.systemOrange,
        ),
        OverviewState(partial: true) => (
          '部分数据未更新',
          CupertinoColors.systemOrange,
        ),
        OverviewState(data: OverviewData(hasServiceFailures: true)) => (
          '部分服务异常',
          CupertinoColors.systemOrange,
        ),
        _ => ('AstrBot 正常运行', CupertinoColors.systemGreen),
      };

      ActivitySummary summary(ActivityMetric metric) {
        final messages = metric == ActivityMetric.messages;
        return ActivitySummary(
          metric: metric,
          total: messages ? data?.messages : data?.tokens,
          series:
              (messages ? data?.messageSeries : data?.tokenSeries) ?? const [],
          onTap: onOpenTrend == null ? null : () => onOpenTrend!(metric),
        );
      }

      return _OverviewLayout(
        onOpenSettings: onOpenSettings,
        activityTitle: stale ? '最近活动' : '今日活动',
        servicesTitle: stale ? '最后已知服务状态' : '服务状态',
        statusCard: PreviewStatusCard(
          status: status,
          color: color,
          detail: _instanceDetail(state),
        ),
        messages: summary(ActivityMetric.messages),
        tokens: summary(ActivityMetric.tokens),
        serviceRows: [
          for (final category in ServiceCategory.values)
            OverviewServiceRow(
              category: category,
              value: overviewServiceSummary(data, category),
              onTap: onOpenService == null
                  ? null
                  : () => onOpenService!(category),
            ),
        ],
        extraSections: extraSections,
      );
    },
  );

  String _instanceDetail(OverviewState state) {
    final data = state.data;
    if (!state.online || state.cached) {
      if (data == null) return '$instanceLabel · 最后更新时间暂无数据';
      final time = activityTime(data.observedAt, date: false);
      final day = activityTime(data.observedAt, date: true);
      final currentDay = activityTime(state.now, date: true);
      return '$instanceLabel · 最后更新 ${day == currentDay ? time : '$day $time'}';
    }
    final startedAt = data?.startedAt;
    if (startedAt == null || data == null) return instanceLabel;
    final uptime = data.observedAt.difference(startedAt);
    return '$instanceLabel · 已运行 ${uptime.inDays} 天 ${uptime.inHours % 24} 小时';
  }
}

String overviewServiceSummary(
  OverviewData? data,
  ServiceCategory category,
) => switch ((category, data)) {
  (ServiceCategory.platforms, OverviewData(onlinePlatforms: final count?)) =>
    '$count 个在线',
  (ServiceCategory.providers, OverviewData(availableProviders: final count?)) =>
    '$count 个可用',
  (ServiceCategory.plugins, OverviewData(enabledPlugins: final count?)) =>
    '$count 个',
  _ => '暂无数据',
};

class _OverviewLayout extends StatelessWidget {
  const _OverviewLayout({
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
