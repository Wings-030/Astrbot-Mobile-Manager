// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_resources.dart';
import '../../data/management/plugin_workbench.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../../data/overview/overview_repository.dart';
import '../management/service_category.dart';
import 'activity_metric.dart';
import 'activity_summary.dart';
import 'overview_module_settings.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({
    super.key,
    required this.repository,
    required this.instanceLabel,
    required this.onOpenMore,
    this.onOpenProfiles,
    this.profileSection,
    this.onRefreshProfiles,
    this.onOpenLogs,
    this.onOpenTraces,
    this.onOpenStatistics,
    this.onOpenTrend,
    this.onOpenService,
    this.workbench,
    this.pluginsSection,
    this.offlineStatus = '连接中断',
    this.extraSections = const [],
  });

  final OverviewRepository repository;
  final String instanceLabel;
  final VoidCallback onOpenMore;
  final VoidCallback? onOpenProfiles;
  final Widget? profileSection;
  final VoidCallback? onRefreshProfiles;
  final VoidCallback? onOpenLogs;
  final VoidCallback? onOpenTraces;
  final VoidCallback? onOpenStatistics;
  final ValueChanged<ActivityMetric>? onOpenTrend;
  final ValueChanged<ServiceCategory>? onOpenService;
  final PluginWorkbench? workbench;
  final Widget? pluginsSection;
  final String offlineStatus;
  final List<Widget> extraSections;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([repository, workbench]),
    builder: (context, _) {
      final state = repository.state;
      final data = state.data;
      final stale = !state.online || state.cached || state.expired;
      final (status, color) = switch (state) {
        OverviewState(online: false) => (
          offlineStatus,
          CupertinoColors.systemRed,
        ),
        OverviewState(problem: _?) => ('读取失败', CupertinoColors.systemOrange),
        OverviewState(data: null) => ('正在读取服务器数据', CupertinoColors.systemGrey),
        _ when state.expired => ('概览数据已过期', CupertinoColors.systemOrange),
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

      final host = data?.hostResources;
      final resourceTime = data?.hostObservedAt;
      final observedAt = data?.observedAt;
      final time = observedAt == null
          ? null
          : _observationTime(observedAt, state.now);
      final uptime = data == null ? null : _uptime(data);
      final personalization = workbench;
      final modules =
          personalization?.modules ??
          DashboardHomePreferences.completeModules(const []);
      final hasFavorites =
          personalization?.favorites.any(
            (favorite) => !personalization.isMissing(favorite.page.id),
          ) ??
          false;

      Widget? buildModule(OverviewModule module) => switch (module) {
        OverviewModule.profiles =>
          profileSection ??
              PreviewSection(
                rows: [
                  PreviewRow(
                    label: '配置档案',
                    detail: '查看或编辑对话模型配置',
                    onTap: onOpenProfiles,
                  ),
                ],
              ),
        OverviewModule.logs => PreviewSection(
          rows: [PreviewRow(label: '运行日志', onTap: onOpenLogs)],
        ),
        OverviewModule.plugins => hasFavorites ? pluginsSection : null,
        OverviewModule.activity => _OverviewSection(
          title: stale ? '最近活动' : '今日活动',
          child: ActivitySummaries(
            messages: summary(ActivityMetric.messages),
            tokens: summary(ActivityMetric.tokens),
          ),
        ),
        OverviewModule.metrics => PreviewSection(
          title: '运行数据',
          rows: [
            PreviewRow(label: '资源监控', onTap: () => _openResources(context)),
            PreviewRow(label: '活动统计', onTap: onOpenStatistics),
            PreviewRow(
              label: stale ? '上次统计的活跃会话' : '今日活跃会话',
              value: data?.activeSessions?.toString() ?? '—',
            ),
            PreviewRow(label: 'Trace', onTap: onOpenTraces),
          ],
        ),
        OverviewModule.services => _OverviewSection(
          title: stale ? '最后已知服务状态' : '服务状态',
          child: PreviewSection(
            rows: [
              for (final category in ServiceCategory.values)
                OverviewServiceRow(
                  category: category,
                  value: overviewServiceSummary(data, category),
                  onTap: onOpenService == null
                      ? null
                      : () => onOpenService!(category),
                ),
            ],
          ),
        ),
      };
      return PreviewPage(
        title: '概览',
        leading: personalization == null
            ? null
            : CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.square(PreviewStyle.targetSize),
                onPressed: () =>
                    openOverviewModuleSettings(context, personalization),
                child: const Text('编辑'),
              ),
        trailing: CupertinoButton(
          key: const ValueKey('overview-more'),
          onPressed: onOpenMore,
          padding: EdgeInsets.zero,
          minimumSize: Size.square(PreviewStyle.targetSize),
          child: const Icon(CupertinoIcons.gear, semanticLabel: '打开更多'),
        ),
        onRefresh: state.online
            ? () async {
                onRefreshProfiles?.call();
                await Future.wait([
                  repository.refresh(force: true),
                  if (personalization != null)
                    personalization.refreshIfNeeded(),
                ]);
              }
            : null,
        sections: [
          PreviewStatusCard(
            status: status,
            color: color,
            detail: [
              instanceLabel,
              if (stale) '最后更新 ${time ?? '暂无数据'}' else ?uptime,
            ].join(' · '),
            caption: data == null
                ? null
                : [
                    if (stale)
                      state.expired ? '缓存 · 已过期' : '缓存'
                    else
                      '实时 · 更新于 $time',
                    if (stale && uptime != null) uptime,
                  ].join(' · '),
            footer: host == null
                ? null
                : Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      Text('主机 CPU ${_percent(host.cpuPercent)}'),
                      Text('内存 ${_usagePercent(host.memory)}'),
                      Text('数据盘 ${_usagePercent(host.disk)}'),
                      if (!stale &&
                          resourceTime != null &&
                          resourceTime != observedAt)
                        Text('上次采样 ${activityTime(resourceTime, date: false)}'),
                    ],
                  ),
          ),
          for (final setting in modules) ...[
            if (setting.module == OverviewModule.activity) ...extraSections,
            if (setting.visible)
              if (buildModule(setting.module) case final Widget section)
                KeyedSubtree(key: ValueKey(setting.module), child: section),
          ],
        ],
      );
    },
  );

  Future<void> _openResources(BuildContext context) => pushPreviewPage(
    context,
    title: '资源监控',
    builder: (_) => ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final state = repository.state;
        return PreviewPage(
          title: '资源监控',
          onRefresh: state.online
              ? () => repository.refresh(force: true)
              : null,
          sections: [_ResourcesSection(state: state)],
        );
      },
    ),
  );

  String _observationTime(DateTime observedAt, DateTime now) {
    final time = activityTime(observedAt, date: false);
    final day = activityTime(observedAt, date: true);
    return day == activityTime(now, date: true) ? time : '$day $time';
  }

  String? _uptime(OverviewData data) {
    final start = data.startedAt;
    final host = data.hostResources;
    final (label, uptime) = switch ((start, host)) {
      (final instant?, _) => ('已运行', data.observedAt.difference(instant)),
      (null, final host?) => ('主机已运行', Duration(seconds: host.uptimeSeconds)),
      _ => ('', null),
    };
    if (uptime == null || uptime.isNegative) return null;
    final text = uptime.inDays > 0
        ? '${uptime.inDays} 天 ${uptime.inHours % 24} 小时'
        : '${uptime.inHours} 小时 ${uptime.inMinutes % 60} 分钟';
    return '$label $text';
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
      if (state.online &&
          !state.cached &&
          !state.expired &&
          observedAt == data?.observedAt) {
        return '更新于 $time';
      }
      return '上次采样 ${activityTime(observedAt, date: true)} $time';
    }

    return Column(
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
    );
  }

  static String _capacity(ResourceUsage? value) {
    if (value == null) return '—';
    const gib = 1024 * 1024 * 1024;
    return '${(value.used / gib).toStringAsFixed(1)} / ${(value.total / gib).toStringAsFixed(1)} GiB';
  }
}

String _percent(double? value) =>
    value == null ? '—' : '${value.toStringAsFixed(1)}%';

String _usagePercent(ResourceUsage? value) => value == null || value.total <= 0
    ? '—'
    : '${(value.used * 100 / value.total).round()}%';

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
