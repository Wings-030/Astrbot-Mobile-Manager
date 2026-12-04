// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../overview/activity_metric.dart';
import '../overview/live_activity_trend_page.dart';
import 'service_list_page.dart';

enum LiveResource {
  platforms('消息平台', AstrBotOperation.listBots, field: 'bots', flag: 'enable'),
  providers(
    '模型提供商',
    AstrBotOperation.listProviders,
    field: 'providers',
    flag: 'enable',
  ),
  plugins('已安装插件', AstrBotOperation.listPlugins, id: 'name', flag: 'activated'),
  profiles('配置文件', AstrBotOperation.listConfigProfiles, field: 'info_list'),
  routes('会话映射', AstrBotOperation.listConfigRoutes, field: 'routing'),
  personas('人格', AstrBotOperation.listPersonas, id: 'persona_id'),
  agents('子代理', AstrBotOperation.listAgentConfigs, id: 'id'),
  knowledge(
    '知识库',
    AstrBotOperation.listKnowledgeBases,
    field: 'items',
    id: 'kb_id',
  ),
  jobs('计划任务', AstrBotOperation.listCronJobs, id: 'job_id', flag: 'enabled'),
  templates('文转图', AstrBotOperation.listT2iTemplates, id: 'name'),
  market('插件市场', AstrBotOperation.listPluginMarket),
  views('插件视图', AstrBotOperation.listPlugins, id: 'name'),
  commands(
    '命令',
    AstrBotOperation.listCommands,
    field: 'items',
    id: 'handler_full_name',
    flag: 'enabled',
  ),
  tools('工具', AstrBotOperation.listTools, id: 'name', flag: 'active'),
  mcp('MCP', AstrBotOperation.listMcpServers, id: 'name', flag: 'active'),
  skills(
    'Skills',
    AstrBotOperation.listSkills,
    field: 'skills',
    id: 'name',
    flag: 'active',
  ),
  logs('日志', AstrBotOperation.getLogHistory, field: 'logs'),
  traces('Trace', AstrBotOperation.listTraces, field: 'traces', id: 'trace_id'),
  backups('备份', AstrBotOperation.listBackups, field: 'items', id: 'filename');

  const LiveResource(
    this.title,
    this.operation, {
    this.field,
    this.id = 'id',
    this.flag,
  });
  final String title;
  final AstrBotOperation operation;
  final String? field;
  final String id;
  final String? flag;

  static LiveResource service(ServiceCategory category) => switch (category) {
    ServiceCategory.platforms => platforms,
    ServiceCategory.providers => providers,
    ServiceCategory.plugins => plugins,
  };
}

String liveServiceSummary(AstrBotOverview? data, ServiceCategory category) {
  final records = switch (category) {
    ServiceCategory.platforms => data?.platforms,
    ServiceCategory.providers => data?.providers,
    ServiceCategory.plugins => data?.plugins,
  };
  if (records == null) return '暂无数据';
  final active = category == ServiceCategory.platforms ? '运行中' : '已启用';
  final count = records.where((record) => record.status == active).length;
  return category == ServiceCategory.plugins ? '$count 个' : '$count 个$active';
}

Future<void> openLiveResource(
  BuildContext context,
  DashboardSession session,
  LiveResource resource,
) => pushPreviewPage(
  context,
  title: resource.title,
  builder: (_) => LiveResourcePage(session: session, resource: resource),
);

class LiveManagementPage extends StatelessWidget {
  const LiveManagementPage({
    super.key,
    required this.session,
    required this.onOpenWebUi,
  });

  final DashboardSession session;
  final VoidCallback onOpenWebUi;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.authenticated) {
        return const DashboardSignInPrompt(title: '管理');
      }
      PreviewRow row(LiveResource resource) => PreviewRow(
        label: resource.title,
        onTap: () => openLiveResource(context, session, resource),
      );
      return PreviewPage(
        title: '管理',
        sections: [
          PreviewSection(
            title: '服务',
            rows: [
              for (final category in ServiceCategory.values)
                PreviewRow(
                  label: LiveResource.service(category).title,
                  value: liveServiceSummary(session.overview, category),
                  leading: ServiceIcon(category: category),
                  onTap: () => openLiveResource(
                    context,
                    session,
                    LiveResource.service(category),
                  ),
                ),
            ],
          ),
          PreviewSection(
            title: '配置与任务',
            rows: [
              row(LiveResource.profiles),
              row(LiveResource.routes),
              row(LiveResource.personas),
              row(LiveResource.agents),
              row(LiveResource.knowledge),
              row(LiveResource.jobs),
              row(LiveResource.templates),
            ],
          ),
          PreviewSection(
            title: '扩展',
            rows: [
              row(LiveResource.market),
              row(LiveResource.views),
              row(LiveResource.commands),
              row(LiveResource.tools),
              row(LiveResource.mcp),
              row(LiveResource.skills),
            ],
          ),
          PreviewSection(
            title: '运行记录',
            rows: [
              PreviewRow(
                label: '统计',
                onTap: () => pushPreviewPage(
                  context,
                  title: '统计',
                  builder: (context) => PreviewPage(
                    title: '统计',
                    sections: [
                      PreviewSection(
                        rows: [
                          for (final metric in ActivityMetric.values)
                            PreviewRow(
                              label: metric.trendTitle,
                              onTap: () => pushPreviewPage(
                                context,
                                title: metric.trendTitle,
                                builder: (_) => LiveActivityTrendPage(
                                  session: session,
                                  metric: metric,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              row(LiveResource.logs),
              row(LiveResource.traces),
            ],
          ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '打开 WebUI',
                onTap: session.online ? onOpenWebUi : null,
              ),
            ],
          ),
        ],
      );
    },
  );
}

class LiveResourcePage extends StatefulWidget {
  const LiveResourcePage({
    super.key,
    required this.session,
    required this.resource,
  });

  final DashboardSession session;
  final LiveResource resource;

  @override
  State<LiveResourcePage> createState() => _LiveResourcePageState();
}

class _LiveResourcePageState extends State<LiveResourcePage> {
  late Future<List<_LiveItem>> _items = _fetch();
  String _query = '';

  Future<List<_LiveItem>> _fetch() async {
    final resource = widget.resource;
    final data = await widget.session.api.sdk.json(resource.operation);
    Object? records = resource.field == null
        ? data
        : dashboardObject(data)[resource.field];
    if (resource == LiveResource.routes) {
      records = [
        for (final entry in dashboardObject(records).entries)
          {'id': entry.key, 'name': entry.key, 'description': entry.value},
      ];
    }
    if (resource == LiveResource.views) {
      records = [
        for (final plugin in dashboardRecords(data))
          if (plugin['views'] case final List views)
            for (final view in views)
              if (view is Map<String, dynamic>)
                {
                  'name': view['name'],
                  'display_name': view['display_name'] ?? view['title'],
                  'description': plugin['display_name'] ?? plugin['name'],
                },
      ];
    }
    if (records is Map<String, dynamic>) {
      final items =
          records['items'] ??
          records['entries'] ??
          records['plugins'] ??
          records['views'];
      if (items is List) records = items;
    }
    if (resource == LiveResource.market && records is Map<String, dynamic>) {
      records = [
        for (final entry in records.entries)
          if (entry.value case final Map<String, dynamic> plugin)
            {'name': entry.key, ...plugin},
      ];
    }
    if (records is! List) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    return [
      for (final record in records)
        if (record is Map<String, dynamic>)
          _itemFromRecord(resource, record)
        else if (resource == LiveResource.logs && record is String)
          (id: null, title: record, detail: null, enabled: null),
    ];
  }

  void _reload() => setState(() => _items = _fetch());

  Future<void> _view(_LiveItem item) async {
    await pushPreviewPage(
      context,
      title: item.title,
      builder: (_) => _LiveResourceDetail(
        item: item,
        session: widget.session,
        resource: widget.resource,
        onChanged: () {
          if (mounted) _reload();
          unawaited(widget.session.refreshOverview());
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.resource.title,
    trailing: ChatIconButton(
      label: '刷新',
      icon: CupertinoIcons.refresh,
      onPressed: _reload,
    ),
    sections: [
      CupertinoSearchTextField(
        placeholder: '搜索${widget.resource.title}',
        onChanged: (text) => setState(() => _query = text.trim().toLowerCase()),
      ),
      DashboardData(
        future: _items,
        onRetry: _reload,
        builder: (context, entries) {
          final visible = entries
              .where(
                (item) => '${item.title} ${item.detail ?? ''}'
                    .toLowerCase()
                    .contains(_query),
              )
              .toList();
          return PreviewSection(
            rows: [
              if (visible.isEmpty)
                PreviewRow(label: entries.isEmpty ? '暂无记录' : '找不到匹配的记录'),
              for (final item in visible)
                PreviewRow(
                  label: item.title,
                  detail: item.detail,
                  value: item.enabled == null
                      ? null
                      : item.enabled!
                      ? '启用'
                      : '停用',
                  onTap: () => _view(item),
                ),
            ],
          );
        },
      ),
    ],
  );
}

typedef _LiveItem = ({String? id, String title, String? detail, bool? enabled});

_LiveItem _itemFromRecord(LiveResource resource, Map<String, dynamic> data) {
  final id = dashboardLabel(data[resource.id]) ?? dashboardLabel(data['id']);
  return (
    id: id,
    title:
        dashboardLabel(data['display_name']) ??
        dashboardLabel(data['name']) ??
        dashboardLabel(data['title']) ??
        dashboardLabel(data['message']) ??
        dashboardLabel(data['filename']) ??
        dashboardLabel(data['kb_name']) ??
        id ??
        '未命名',
    detail:
        dashboardLabel(data['model']) ??
        dashboardLabel(data['description']) ??
        dashboardLabel(data['desc']) ??
        dashboardLabel(data['cron_expression']) ??
        dashboardLabel(data['version']) ??
        dashboardLabel(data['platform_type']),
    enabled: data[resource.flag] is bool ? data[resource.flag] as bool : null,
  );
}

class _LiveResourceDetail extends StatefulWidget {
  const _LiveResourceDetail({
    required this.item,
    required this.session,
    required this.resource,
    required this.onChanged,
  });

  final _LiveItem item;
  final DashboardSession session;
  final LiveResource resource;
  final VoidCallback onChanged;

  @override
  State<_LiveResourceDetail> createState() => _LiveResourceDetailState();
}

class _LiveResourceDetailState extends State<_LiveResourceDetail> {
  late String _title = widget.item.title;
  late bool? _enabled = widget.item.enabled;
  bool _busy = false;

  Future<bool> _perform(Future<Object?> Function(AstrBotSdk) request) async {
    if (_busy || !mounted) return false;
    setState(() => _busy = true);
    try {
      await request(widget.session.api.sdk);
      if (!mounted) return false;
      widget.onChanged();
      return true;
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(String id, bool enabled) async {
    final applied = await _perform(
      (sdk) => switch (widget.resource) {
        LiveResource.platforms => sdk.setBotEnabledById(
          body: SetBotEnabledByIdBody(botId: id, enabled: enabled),
        ),
        LiveResource.providers => sdk.setProviderEnabledById(
          body: SetProviderEnabledByIdBody(providerId: id, enabled: enabled),
        ),
        LiveResource.plugins => sdk.setPluginEnabledById(
          body: SetPluginEnabledByIdBody(pluginId: id, enabled: enabled),
        ),
        LiveResource.mcp => sdk.setMcpServerEnabledByName(
          body: SetMcpServerEnabledByNameBody(serverName: id, enabled: enabled),
        ),
        LiveResource.jobs => sdk.updateCronJob(
          jobId: id,
          body: CronJobPatchRequest(enabled: enabled),
        ),
        LiveResource.commands => sdk.updateCommand(
          commandId: id,
          body: CommandPatchRequest(enabled: enabled),
        ),
        LiveResource.tools => sdk.setToolEnabled(
          toolId: id,
          body: SetToolEnabledBody(enabled: enabled),
        ),
        LiveResource.skills => sdk.updateSkillByName(
          body: UpdateSkillByNameBody(skillName: id, active: enabled),
        ),
        _ => throw StateError('Unsupported toggle'),
      },
    );
    if (applied && mounted) {
      setState(() => _enabled = enabled);
    }
  }

  Future<void> _rename(String id) async {
    final name = await chatText(context, '重命名', initial: _title);
    if (name == null || !mounted) return;
    final success = await _perform(
      (sdk) => widget.resource == LiveResource.backups
          ? sdk.renameBackup(
              filename: id,
              body: BackupRenameRequest(newName: name),
            )
          : sdk.renameConfigProfile(
              configId: id,
              body: RenameRequest(name: name),
            ),
    );
    if (success && mounted) setState(() => _title = name);
  }

  Future<void> _runTask(String id) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('立即执行任务？'),
        content: Text(_title),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('执行'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (await _perform((sdk) => sdk.runCronJob(jobId: id)) && mounted) {
      await dashboardMessage(context, '已提交执行请求。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.item.id;
    final online = widget.session.online && !_busy;
    return PreviewPage(
      title: _title,
      sections: [
        PreviewSection(
          rows: [
            if (widget.item.detail case final detail?)
              PreviewRow(label: '详情', detail: detail),
            if (id != null && id != _title) PreviewRow(label: '标识', detail: id),
            if (_enabled case final enabled?)
              PreviewRow(
                label: '启用',
                trailing: CupertinoSwitch(
                  value: enabled,
                  onChanged: online && id != null
                      ? (value) => unawaited(_toggle(id, value))
                      : null,
                ),
              ),
            if (id != null &&
                (widget.resource == LiveResource.profiles ||
                    widget.resource == LiveResource.backups))
              PreviewRow(
                label: '重命名',
                onTap: online ? () => _rename(id) : null,
              ),
            if (id != null && widget.resource == LiveResource.jobs)
              PreviewRow(
                label: '立即执行',
                onTap: online ? () => _runTask(id) : null,
              ),
            if (id != null && widget.resource == LiveResource.templates)
              PreviewRow(
                label: '设为当前模板',
                onTap: online
                    ? () async {
                        final applied = await _perform(
                          (sdk) => sdk.setActiveT2iTemplate(
                            body: NameRequest(name: id),
                          ),
                        );
                        if (applied && context.mounted) {
                          await dashboardMessage(context, '已设为当前模板。');
                        }
                      }
                    : null,
              ),
          ],
        ),
        if (_busy) const Center(child: CupertinoActivityIndicator()),
      ],
    );
  }
}
