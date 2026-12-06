// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../components/preview_tabs.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../management/live_core_management_page.dart';
import '../overview/live_log_page.dart';
import 'live_account_page.dart';
import 'live_maintenance_page.dart';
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
                    : () => PreviewTabs.select(context, 0),
              ),
              PreviewRow(
                label: '打开 WebUI',
                detail: session.profile.canOpenWebUi
                    ? (session.profile.usesSsh ? null : '在系统浏览器中打开')
                    : '此配置用于原生面板',
                onTap: session.online && session.profile.canOpenWebUi
                    ? onOpenWebUi
                    : null,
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
