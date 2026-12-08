// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import 'components/dashboard_shell.dart';
import 'components/preview_page.dart';
import 'components/preview_style.dart';
import 'demo/demo_data.dart';
import 'demo/demo_store.dart';
import 'demo/demo_overview_repository.dart';
import 'demo/demo_profile_models.dart';
import 'demo/demo_management.dart';
import 'management/managed_catalog.dart';
import 'management/management_page.dart';
import 'management/operation_pages.dart';
import 'management/service_category.dart';
import 'management/service_list_page.dart';
import 'overview/activity_metric.dart';
import 'overview/activity_trend_page.dart';
import 'overview/overview_page.dart';
import 'overview/overview_profile_models.dart';
import 'settings/settings_page.dart';

class MobilePreviewApp extends StatefulWidget {
  const MobilePreviewApp({super.key});

  @override
  State<MobilePreviewApp> createState() => _MobilePreviewAppState();
}

class _MobilePreviewAppState extends State<MobilePreviewApp> {
  final _demo = DemoStore();
  late final _overview = DemoOverviewRepository(_demo);
  late final _profileModels = DemoProfileModelsRepository(_demo.management);
  int _profileRefresh = 0;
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
    overview: _sample(
      (context, data) => OverviewPage(
        repository: _overview,
        instanceLabel: '香港服务器',
        onOpenMore: () => DashboardTab.more.select(context),
        onRefreshProfiles: () => setState(() => _profileRefresh++),
        profileSection: OverviewProfileModels(
          key: ValueKey(data.scenario),
          repository: _profileModels,
          online: data.connected,
          refresh: _profileRefresh,
          onOpenProfiles: () async {
            await openManagedCatalog(
              context,
              _demo.management,
              ManagedKind.profile,
            );
            if (mounted) setState(() => _profileRefresh++);
          },
        ),
        onOpenLogs: () => openManagedLogs(context, _demo),
        onOpenTraces: () => openManagedTraces(context, _demo.management),
        onOpenStatistics: () => openManagedStatistics(context, _demo),
        onOpenTrend: (metric) => _openTrend(context, metric),
        onOpenService: (category) => _openService(context, category),
      ),
    ),
    configuration: _sample(
      (context, data) => DemoConfigurationPage(
        data: data,
        store: _demo,
        onOpenService: (category) => _openService(context, category),
      ),
    ),
    extensions: _sample(
      (context, data) => DemoExtensionsPage(
        data: data,
        store: _demo,
        onOpenService: (category) => _openService(context, category),
      ),
    ),
    more: _sample(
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
