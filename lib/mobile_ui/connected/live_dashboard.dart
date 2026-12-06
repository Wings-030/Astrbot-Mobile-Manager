// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/dashboard_shell.dart';
import '../components/preview_style.dart';
import '../conversations/live_conversations_page.dart';
import '../management/live_management_page.dart';
import '../overview/live_overview_page.dart';
import '../settings/live_settings_page.dart';
import 'dashboard_session.dart';

class LiveDashboard extends StatefulWidget {
  const LiveDashboard({
    super.key,
    required this.session,
    required this.theme,
    required this.onThemeSelected,
    required this.onOpenServer,
    required this.onOpenWebUi,
    required this.onOpenPluginView,
    required this.onOpenConnection,
  });

  final DashboardSession session;
  final PreviewTheme theme;
  final ValueChanged<PreviewTheme> onThemeSelected;
  final VoidCallback onOpenServer;
  final VoidCallback onOpenWebUi;
  final void Function(String plugin, String view) onOpenPluginView;
  final VoidCallback onOpenConnection;

  @override
  State<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<LiveDashboard> {
  DashboardSession get _session => widget.session;
  GlassMode _glassMode = GlassMode.automatic;
  bool _reduceTransparency = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) => DashboardConnectionScope(
      session: _session,
      child: DashboardShell(
        key: ValueKey((_session.authenticated, _session.accountGeneration)),
        initialTab: _session.selectedTab,
        onTabSelected: _session.selectTab,
        theme: widget.theme,
        glassMode: _glassMode,
        reduceTransparency: _reduceTransparency,
        tabs: [
          (
            label: '概览',
            icon: CupertinoIcons.chart_bar,
            builder: (_) => LiveOverviewPage(
              session: _session,
              onOpenWebUi: widget.onOpenWebUi,
              onOpenPluginView: widget.onOpenPluginView,
              onOpenConnection: widget.onOpenConnection,
            ),
          ),
          (
            label: '会话',
            icon: CupertinoIcons.chat_bubble_2,
            builder: (_) => LiveConversationsPage(
              session: _session,
              onOpenWebUi: widget.onOpenWebUi,
            ),
          ),
          (
            label: '管理',
            icon: CupertinoIcons.square_grid_2x2,
            builder: (_) => LiveManagementPage(
              session: _session,
              onOpenWebUi: widget.onOpenWebUi,
              onOpenPluginView: widget.onOpenPluginView,
            ),
          ),
          (
            label: '设置',
            icon: CupertinoIcons.gear,
            builder: (_) => LiveSettingsPage(
              session: _session,
              onThemeSelected: widget.onThemeSelected,
              onGlassSelected: (mode) => setState(() => _glassMode = mode),
              onReduceTransparencyChanged: (value) =>
                  setState(() => _reduceTransparency = value),
              onOpenServer: widget.onOpenServer,
              onOpenWebUi: widget.onOpenWebUi,
            ),
          ),
        ],
      ),
    ),
  );
}
