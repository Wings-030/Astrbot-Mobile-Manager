// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import 'components/dashboard_shell.dart';
import 'components/preview_page.dart';
import 'components/preview_style.dart';
import 'components/preview_tabs.dart';
import 'conversations/conversations_page.dart';
import 'demo/demo_data.dart';
import 'demo/demo_store.dart';
import 'demo/demo_overview_repository.dart';
import 'management/management_page.dart';
import 'management/service_category.dart';
import 'management/service_list_page.dart';
import 'overview/activity_metric.dart';
import 'overview/activity_trend_page.dart';
import 'overview/overview_page.dart';
import 'settings/settings_page.dart';
import 'settings/system_pages.dart';

class MobilePreviewApp extends StatefulWidget {
  const MobilePreviewApp({super.key});

  @override
  State<MobilePreviewApp> createState() => _MobilePreviewAppState();
}

class _MobilePreviewAppState extends State<MobilePreviewApp> {
  final _demo = DemoStore();
  late final _overview = DemoOverviewRepository(_demo);
  PreviewTheme _theme = PreviewTheme.system;
  GlassMode _glassMode = GlassMode.automatic;
  bool _reduceTransparency = false;

  @override
  void dispose() {
    _demo.dispose();
    super.dispose();
  }

  WidgetBuilder _sample(Widget Function(BuildContext, DemoSnapshot) page) =>
      (_) => ListenableBuilder(
        listenable: _demo,
        builder: (context, _) => page(context, _demo.snapshot),
      );

  void _openService(BuildContext context, ServiceCategory category) {
    unawaited(
      pushPreviewPage(
        context,
        title: category.title,
        builder: _sample(
          (_, data) => ServiceListPage(
            category: category,
            data: data,
            store: _demo.management,
          ),
        ),
      ),
    );
  }

  void _openTrend(BuildContext context, ActivityMetric metric) {
    unawaited(
      pushPreviewPage(
        context,
        title: metric.trendTitle,
        builder: _sample(
          (_, data) => ActivityTrendPage(data: data, metric: metric),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DashboardShell(
    theme: _theme,
    glassMode: _glassMode,
    reduceTransparency: _reduceTransparency,
    overview: (context) => OverviewPage(
      repository: _overview,
      instanceLabel: '香港服务器',
      onOpenSettings: () =>
          PreviewTabs.select(context, DashboardTab.settings.index),
      onOpenTrend: (metric) => _openTrend(context, metric),
      onOpenService: (category) => _openService(context, category),
      onOpenDiagnostics: () => openDemoDiagnostics(context, _demo),
    ),
    conversations: (_) => ConversationsPage(store: _demo.chat),
    management: _sample(
      (context, data) => ManagementPage(
        data: data,
        store: _demo,
        onOpenService: (category) => _openService(context, category),
      ),
    ),
    settings: _sample(
      (_, data) => PreviewSettingsPage(
        scenario: data.scenario,
        demo: _demo,
        onScenarioSelected: _demo.selectScenario,
        onThemeSelected: (theme) => setState(() => _theme = theme),
        onGlassSelected: (mode) => setState(() => _glassMode = mode),
        onReduceTransparencyChanged: (value) =>
            setState(() => _reduceTransparency = value),
      ),
    ),
  );
}
