// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_resources.dart';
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
    this.onOpenDiagnostics,
    this.extraSections = const [],
  });

  final OverviewRepository repository;
  final String instanceLabel;
  final VoidCallback onOpenSettings;
  final ValueChanged<ActivityMetric>? onOpenTrend;
  final ValueChanged<ServiceCategory>? onOpenService;
  final VoidCallback? onOpenDiagnostics;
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
        resources: [
          _ResourcesSection(state: state),
          if (onOpenDiagnostics != null)
            PreviewSection(
              rows: [PreviewRow(label: '日志与诊断', onTap: onOpenDiagnostics)],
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
    if (data == null) return instanceLabel;
    final uptime = switch (data) {
      OverviewData(hostResources: final host?, hostObservedAt: final time?)
          when time == data.observedAt =>
        Duration(seconds: host.uptimeSeconds),
      OverviewData(startedAt: final time?) => data.observedAt.difference(time),
      _ => null,
    };
    if (uptime == null) return instanceLabel;
    final text = uptime.inDays > 0
        ? '${uptime.inDays} 天 ${uptime.inHours % 24} 小时'
        : '${uptime.inHours} 小时 ${uptime.inMinutes % 60} 分钟';
    return '$instanceLabel · 已运行 $text';
  }
}

class _ResourcesSection extends StatelessWidget {
  const _ResourcesSection({required this.state});

  final OverviewState state;

  @override
  Widget build(BuildContext context) {
    final data = state.data;
    final host = data?.hostResources;
    final process = data?.processResources;

    String reading(DateTime? observedAt) {
      if (observedAt == null) {
        return state.refreshing ? '正在读取' : '暂无数据';
      }
      final time = activityTime(observedAt, date: false);
      if (state.online && !state.cached && observedAt == data?.observedAt) {
        return '更新于 $time';
      }
      return '上次采样 ${activityTime(observedAt, date: true)} $time';
    }

    return _OverviewSection(
      title: '资源监控',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreviewSection(
            title: '服务器 · ${reading(data?.hostObservedAt)}',
            rows: [
              PreviewRow(label: 'CPU', value: _percent(host?.cpuPercent)),
              PreviewRow(label: '内存', detail: _capacity(host?.memory)),
              PreviewRow(label: '数据盘', detail: _capacity(host?.disk)),
            ],
          ),
          const SizedBox(height: 12),
          PreviewSection(
            title: 'AstrBot 进程 · ${reading(data?.processObservedAt)}',
            rows: [
              PreviewRow(label: 'CPU', value: _percent(process?.cpuPercent)),
              PreviewRow(
                label: '驻留内存',
                value: process == null ? '—' : '${process.memoryMib} MiB',
              ),
              PreviewRow(
                label: 'Python 活跃线程',
                value: process?.threads.toString() ?? '—',
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _percent(double? value) =>
      value == null ? '—' : '${value.toStringAsFixed(1)}%';

  static String _capacity(ResourceUsage? value) {
    if (value == null) return '—';
    const gib = 1024 * 1024 * 1024;
    return '${(value.used / gib).toStringAsFixed(1)} / ${(value.total / gib).toStringAsFixed(1)} GiB';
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
    required this.resources,
    this.activityTitle = '今日活动',
    this.servicesTitle = '服务状态',
    this.extraSections = const [],
  });

  final VoidCallback onOpenSettings;
  final Widget statusCard;
  final ActivitySummary messages;
  final ActivitySummary tokens;
  final List<Widget> serviceRows;
  final List<Widget> resources;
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
      ...resources,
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
