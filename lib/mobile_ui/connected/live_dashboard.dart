// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/dashboard_shell.dart';
import '../components/preview_style.dart';
import '../management/live_management_page.dart';
import '../overview/live_overview_page.dart';
import '../settings/live_settings_page.dart';
import 'dashboard_session.dart';

class LiveDashboard extends StatefulWidget {
  const LiveDashboard({
    super.key,
    required this.session,
    required this.theme,
    required this.reduceTransparency,
    required this.onThemeSelected,
    required this.onReduceTransparencyChanged,
    required this.onOpenServer,
    required this.onOpenWebUi,
    required this.onOpenPluginView,
    required this.onOpenConnection,
  });

  final DashboardSession session;
  final PreviewTheme theme;
  final bool reduceTransparency;
  final ValueChanged<PreviewTheme> onThemeSelected;
  final ValueChanged<bool> onReduceTransparencyChanged;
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) => DashboardConnectionScope(
      session: _session,
      child: DashboardShell(
        key: ValueKey((_session.authenticated, _session.accountGeneration)),
        initialTab: DashboardTab.values[_session.selectedTab],
        onTabSelected: (tab) {
          _session.selectTab(tab.index);
          if (_session.authenticated && tab != DashboardTab.more) {
            unawaited(_session.overviewRepository.refresh());
          }
        },
        theme: widget.theme,
        glassMode: _glassMode,
        reduceTransparency: widget.reduceTransparency,
        overview: (_) => LiveOverviewPage(
          session: _session,
          onOpenWebUi: widget.onOpenWebUi,
          onOpenPluginView: widget.onOpenPluginView,
          onOpenConnection: widget.onOpenConnection,
        ),
        configuration: (_) => LiveConfigurationPage(session: _session),
        extensions: (_) => LiveExtensionsPage(
          session: _session,
          onOpenPluginView: widget.onOpenPluginView,
          onOpenWebUi: widget.onOpenWebUi,
        ),
        more: (_) => LiveSettingsPage(
          session: _session,
          onThemeSelected: widget.onThemeSelected,
          onGlassSelected: (mode) => setState(() => _glassMode = mode),
          onReduceTransparencyChanged: widget.onReduceTransparencyChanged,
          onOpenServer: widget.onOpenServer,
          onOpenWebUi: widget.onOpenWebUi,
        ),
      ),
    ),
  );
}
