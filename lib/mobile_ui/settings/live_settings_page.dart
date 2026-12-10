// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../data/management/live_core_management_repository.dart';
import '../components/dashboard_shell.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/live_chat_records.dart';
import '../conversations/live_communication_page.dart';
import '../conversations/live_conversation_groups.dart';
import '../conversations/live_conversations_page.dart';
import '../management/live_core_management_page.dart';
import '../overview/live_log_page.dart';
import 'live_account_page.dart';
import 'live_maintenance_page.dart';
import 'settings_index.dart';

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
      final canRead = session.online && session.authenticated;
      final canOpenConversationTools = session.verifiedChannel != null;
      final canOpenWebUi = session.profile.canOpenWebUi;
      final chatWebUi = canOpenWebUi ? onOpenWebUi : null;
      return SettingsIndex(
        onThemeSelected: onThemeSelected,
        onGlassSelected: onGlassSelected,
        onReduceTransparencyChanged: onReduceTransparencyChanged,
        conversations: [
          PreviewRow(
            label: '会话与聊天',
            onTap: session.authenticated
                ? () => pushPreviewPage(
                    context,
                    title: '会话',
                    builder: (_) => LiveConversationsPage(
                      session: session,
                      onOpenWebUi: chatWebUi,
                    ),
                  )
                : () => DashboardTab.overview.select(context),
          ),
          PreviewRow(
            label: '项目与工作区',
            onTap: canOpenConversationTools
                ? () =>
                      openLiveProjects(context, session, onOpenWebUi: chatWebUi)
                : null,
          ),
          PreviewRow(
            label: '历史会话',
            onTap: canOpenConversationTools
                ? () => openLiveHistoryList(context, session)
                : null,
          ),
          PreviewRow(
            label: '会话分组',
            onTap: canOpenConversationTools
                ? () => openLiveConversationGroups(context, session)
                : null,
          ),
          PreviewRow(
            label: '平台消息与实时通信',
            onTap: canOpenConversationTools
                ? () => openLiveCommunication(context, session)
                : null,
          ),
        ],
        serverAndAccount: [
          PreviewRow(
            label: '服务器',
            detail: session.profile.displayName,
            value: session.online ? '已连接' : '连接中断',
            onTap: onOpenServer,
          ),
          PreviewRow(
            label: '账号',
            value: session.username ?? '未登录',
            onTap: session.authenticated
                ? () => openLiveAccount(context, session)
                : () => DashboardTab.overview.select(context),
          ),
        ],
        webUi: PreviewRow(
          label: '打开官方 WebUI',
          detail: canOpenWebUi
              ? (session.profile.usesSsh ? null : '在系统浏览器中打开')
              : '此配置用于原生面板',
          onTap: session.online && canOpenWebUi ? onOpenWebUi : null,
        ),
        maintenance: [
          PreviewRow(
            label: '日志与诊断',
            onTap: canRead ? () => openLiveLogs(context, session) : null,
          ),
          PreviewRow(
            label: '系统运行信息',
            onTap: canRead
                ? () => pushPreviewPage(
                    context,
                    title: '系统运行信息',
                    builder: (_) => _RuntimePage(session),
                  )
                : null,
          ),
          for (final (area, title) in const [
            (MaintenanceArea.backups, '备份与恢复'),
            (MaintenanceArea.updates, '更新与依赖'),
            (MaintenanceArea.storage, '服务器存储'),
            (MaintenanceArea.network, '下载源诊断'),
            (MaintenanceArea.changelog, '版本与公告'),
          ])
            PreviewRow(
              label: title,
              onTap: canRead
                  ? () => openLiveMaintenance(context, session, area)
                  : null,
            ),
        ],
        about: const PreviewRow(label: 'Astrbot', value: '0.4.0-beta'),
      );
    },
  );
}

class _RuntimePage extends StatefulWidget {
  const _RuntimePage(this.session);

  final DashboardSession session;

  @override
  State<_RuntimePage> createState() => _RuntimePageState();
}

class _RuntimePageState extends State<_RuntimePage> {
  late var _settings = _fetch();

  Future<({ConfigMap config, ConfigMap versions})> _fetch() async {
    final session = widget.session;
    final repository = LiveCoreManagementRepository(session.scopedSdk());
    final [config, versions] = await Future.wait([
      repository.systemConfig(),
      session.api.readVersion().then((data) => data.toJson()),
    ]);
    return (config: config, versions: versions);
  }

  void _reload() => setState(() => _settings = _fetch());

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '系统运行信息',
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
          final (config: config, versions: versions) = data;
          final runtime = versions['runtime'];
          return PreviewSection(
            rows: [
              PreviewRow(
                label: '核心版本',
                value: managementText(versions['version']) ?? '未知',
              ),
              PreviewRow(
                label: '面板版本',
                value: managementText(versions['dashboard_version']) ?? '未知',
              ),
              PreviewRow(
                label: '服务器时区',
                detail: managementText(config['timezone']) ?? '服务器默认',
              ),
              PreviewRow(
                label: '日志级别',
                value: managementText(config['log_level']) ?? '未知',
              ),
              if (runtime is Map<String, dynamic>)
                PreviewRow(
                  label: '运行平台',
                  detail: [
                    ?managementText(runtime['os']),
                    ?managementText(runtime['arch']),
                  ].join(' · '),
                ),
            ],
          );
        },
      ),
    ],
  );
}
