// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../models/connection_profile.dart';
import '../../services/connection_controller.dart';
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
    required this.connection,
    required this.profile,
    required this.origin,
    required this.theme,
    required this.onThemeSelected,
    required this.onOpenServer,
    required this.onOpenWebUi,
  });

  final ConnectionController connection;
  final ConnectionProfile profile;
  final Uri origin;
  final PreviewTheme theme;
  final ValueChanged<PreviewTheme> onThemeSelected;
  final VoidCallback onOpenServer;
  final VoidCallback onOpenWebUi;

  @override
  State<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<LiveDashboard> {
  late final _session = DashboardSession(
    widget.connection,
    widget.profile,
    widget.origin,
  );
  GlassMode _glassMode = GlassMode.automatic;
  bool _reduceTransparency = false;

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) => DashboardShell(
      navigationKey: ValueKey(_session.authenticated),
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
          ),
        ),
        (
          label: '会话',
          icon: CupertinoIcons.chat_bubble_2,
          builder: (_) => LiveConversationsPage(session: _session),
        ),
        (
          label: '管理',
          icon: CupertinoIcons.square_grid_2x2,
          builder: (_) => LiveManagementPage(
            session: _session,
            onOpenWebUi: widget.onOpenWebUi,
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
  );
}
