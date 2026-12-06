// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../components/preview_tabs.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../management/live_management_page.dart';
import '../management/live_core_management_page.dart';
import '../overview/live_log_page.dart';
import 'material_preview_page.dart';

class LiveSettingsPage extends StatelessWidget {
  const LiveSettingsPage({
    super.key,
    required this.session,
    required this.onThemeSelected,
    required this.onGlassSelected,
    required this.onReduceTransparencyChanged,
    required this.onOpenServer,
    required this.onOpenWebUi,
  });

  final DashboardSession session;
  final ValueChanged<PreviewTheme> onThemeSelected;
  final ValueChanged<GlassMode> onGlassSelected;
  final ValueChanged<bool> onReduceTransparencyChanged;
  final VoidCallback onOpenServer;
  final VoidCallback onOpenWebUi;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final chrome = PreviewChrome.of(context);
      final canRead = session.online && session.authenticated;
      return PreviewPage(
        title: '设置',
        sections: [
          PreviewSection(
            title: '外观与交互',
            rows: [
              PreviewRow(
                label: '外观',
                value: chrome.theme.label,
                onTap: () async {
                  final theme = await chatOptions(context, '外观', {
                    for (final option in PreviewTheme.values)
                      option: option.label,
                  });
                  if (theme != null && context.mounted) onThemeSelected(theme);
                },
              ),
              MergeSemantics(
                child: PreviewRow(
                  label: '减少透明度',
                  detail: chrome.systemReduceTransparency ? '由系统开启' : null,
                  trailing: SizedBox(
                    height: PreviewStyle.targetSize,
                    child: CupertinoSwitch(
                      value:
                          chrome.reduceTransparency ||
                          chrome.systemReduceTransparency,
                      onChanged: chrome.systemReduceTransparency
                          ? null
                          : onReduceTransparencyChanged,
                    ),
                  ),
                ),
              ),
              PreviewRow(
                label: '材质对照',
                onTap: () => pushPreviewPage(
                  context,
                  title: '材质对照',
                  builder: (_) =>
                      MaterialPreviewPage(onSelected: onGlassSelected),
                ),
              ),
            ],
          ),
          PreviewSection(
            title: '服务器与账号',
            rows: [
              PreviewRow(
                label: '服务器连接',
                value: session.online ? 'SSH 已连接' : '连接中断',
                onTap: onOpenServer,
              ),
              PreviewRow(
                label: '账号',
                value: session.username ?? '未登录',
                onTap: session.authenticated
                    ? () => pushPreviewPage(
                        context,
                        title: '账号',
                        builder: (_) => _AccountPage(session),
                      )
                    : () => PreviewTabs.select(context, 0),
              ),
              PreviewRow(
                label: '打开 WebUI',
                onTap: session.online ? onOpenWebUi : null,
              ),
            ],
          ),
          PreviewSection(
            title: '系统与维护',
            rows: [
              PreviewRow(
                label: '日志与诊断',
                onTap: canRead ? () => openLiveLogs(context, session) : null,
              ),
              PreviewRow(
                label: '系统设置',
                onTap: canRead
                    ? () => pushPreviewPage(
                        context,
                        title: '系统设置',
                        builder: (_) => _RuntimePage(session),
                      )
                    : null,
              ),
              PreviewRow(
                label: '备份',
                onTap: canRead
                    ? () => pushPreviewPage(
                        context,
                        title: '备份',
                        builder: (_) => _BackupsPage(session),
                      )
                    : null,
              ),
              PreviewRow(
                label: '重启',
                onTap: canRead
                    ? () => pushPreviewPage(
                        context,
                        title: '重启',
                        builder: (_) => _RestartPage(session),
                      )
                    : null,
              ),
            ],
          ),
          PreviewSection(
            title: '关于',
            rows: [PreviewRow(label: 'Astrbot', value: '0.2.0')],
          ),
        ],
      );
    },
  );
}

class _AccountPage extends StatelessWidget {
  const _AccountPage(this.session);

  final DashboardSession session;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '账号',
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(label: '面板账号', value: session.username ?? '未登录'),
          if (session.authenticated)
            PreviewRow(
              label: '退出登录',
              onTap: () async {
                try {
                  await session.signOut();
                } on AstrBotApiException catch (error) {
                  if (context.mounted) {
                    await dashboardMessage(context, dashboardError(error));
                  }
                }
              },
            ),
        ],
      ),
    ],
  );
}

class _RuntimePage extends StatefulWidget {
  const _RuntimePage(this.session);

  final DashboardSession session;

  @override
  State<_RuntimePage> createState() => _RuntimePageState();
}

class _RuntimePageState extends State<_RuntimePage> {
  late Future<List<Map<String, dynamic>>> _settings = _fetch();

  Future<List<Map<String, dynamic>>> _fetch() async => (await Future.wait([
    widget.session.api.sdk.getSystemConfig(),
    widget.session.api.readVersion().then((data) => data.toJson()),
  ])).map(dashboardObject).toList();

  void _reload() => setState(() => _settings = _fetch());

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '系统设置',
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(
            label: '管理系统配置',
            onTap: () async {
              await openCoreAdministration(
                context,
                widget.session,
                CoreAdmin.system,
              );
              if (mounted) _reload();
            },
          ),
        ],
      ),
      DashboardData(
        future: _settings,
        onRetry: _reload,
        builder: (context, data) {
          final config = dashboardObject(data.first['config']);
          final versions = data.last;
          final runtime = versions['runtime'];
          return PreviewSection(
            rows: [
              PreviewRow(
                label: '核心版本',
                value: dashboardLabel(versions['version']) ?? '未知',
              ),
              PreviewRow(
                label: '面板版本',
                value: dashboardLabel(versions['dashboard_version']) ?? '未知',
              ),
              PreviewRow(
                label: '服务器时区',
                detail: dashboardLabel(config['timezone']) ?? '服务器默认',
              ),
              PreviewRow(
                label: '日志级别',
                value: dashboardLabel(config['log_level']) ?? '未知',
              ),
              if (runtime is Map<String, dynamic>)
                PreviewRow(
                  label: '运行平台',
                  detail: [
                    ?dashboardLabel(runtime['os']),
                    ?dashboardLabel(runtime['arch']),
                  ].join(' · '),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _BackupsPage extends StatefulWidget {
  const _BackupsPage(this.session);

  final DashboardSession session;

  @override
  State<_BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<_BackupsPage> {
  bool _busy = false;
  String? _taskId;
  Future<Map<String, dynamic>>? _progress;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = dashboardObject(await widget.session.api.sdk.createBackup());
      final id = dashboardLabel(data['task_id']);
      if (id == null) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      if (!mounted) return;
      _taskId = id;
      _refresh();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _refresh() {
    final id = _taskId;
    if (id == null) return;
    setState(() => _progress = _fetch(id));
  }

  Future<Map<String, dynamic>> _fetch(String id) async => dashboardObject(
    await widget.session.api.sdk.getBackupProgress(taskId: id),
  );

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '备份',
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(label: '创建服务器备份', onTap: _busy ? null : _export),
          PreviewRow(
            label: '备份档案',
            onTap: () =>
                openLiveResource(context, widget.session, LiveResource.backups),
          ),
        ],
      ),
      if (_progress case final progress?)
        DashboardData(
          future: progress,
          onRetry: _refresh,
          builder: (context, record) => PreviewSection(
            title: '备份任务',
            rows: [
              PreviewRow(
                label: switch (record['status']) {
                  'completed' => '备份完成',
                  'failed' => '备份失败',
                  'processing' => '正在处理',
                  _ => '等待处理',
                },
                detail: switch (record['result']) {
                  {'filename': final String name} => name,
                  _ => null,
                },
              ),
              PreviewRow(label: '刷新任务', onTap: _refresh),
            ],
          ),
        ),
    ],
  );
}

class _RestartPage extends StatefulWidget {
  const _RestartPage(this.session);

  final DashboardSession session;

  @override
  State<_RestartPage> createState() => _RestartPageState();
}

class _RestartPageState extends State<_RestartPage> {
  bool _busy = false;

  Future<void> _restart() async {
    if (_busy) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('重启 AstrBot？'),
        content: const Text('重启期间，正在运行的任务和消息处理会中断。'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('重启'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.session.api.sdk.restartCore();
      if (mounted) await dashboardMessage(context, '已向服务器发送重启请求。');
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '重启',
    sections: [
      PreviewSection(
        rows: [PreviewRow(label: '重启 AstrBot', onTap: _busy ? null : _restart)],
      ),
    ],
  );
}
