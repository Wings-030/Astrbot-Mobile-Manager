// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'components/preview_page.dart';
import 'components/preview_style.dart';
import 'components/preview_tabs.dart';
import 'conversations/conversations_page.dart';
import 'demo/demo_data.dart';
import 'demo/demo_store.dart';
import 'management/management_page.dart';
import 'management/operation_pages.dart';
import 'management/service_list_page.dart';
import 'overview/activity_metric.dart';
import 'overview/activity_trend_page.dart';
import 'overview/overview_page.dart';
import 'settings/settings_page.dart';

class MobilePreviewApp extends StatefulWidget {
  const MobilePreviewApp({super.key});

  @override
  State<MobilePreviewApp> createState() => _MobilePreviewAppState();
}

class _MobilePreviewAppState extends State<MobilePreviewApp> {
  static const _settingsTab = 3;
  final _demo = DemoStore();
  PreviewTheme _theme = PreviewTheme.system;
  GlassMode _glassMode = GlassMode.automatic;
  bool _reduceTransparency = false;
  bool _systemReduceTransparency = false;
  StreamSubscription<Object?>? _transparencyEvents;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      // Keep the first frame opaque until UIKit sends the current preference.
      _systemReduceTransparency = true;
      _transparencyEvents =
          const EventChannel(
            'app.astrbotmobile/preview_transparency',
          ).receiveBroadcastStream().listen(
            (event) {
              if (event is bool &&
                  mounted &&
                  event != _systemReduceTransparency) {
                setState(() => _systemReduceTransparency = event);
              }
            },
            onError: (Object error) {
              if (error is! MissingPluginException) {
                FlutterError.reportError(FlutterErrorDetails(exception: error));
              }
            },
          );
    }
  }

  @override
  void dispose() {
    unawaited(_transparencyEvents?.cancel());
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
  Widget build(BuildContext context) => CupertinoApp(
    title: 'AstrBot Mobile 预览',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalCupertinoLocalizations.delegates,
    theme: CupertinoThemeData(brightness: _theme.brightness),
    home: PreviewTabs(
      theme: _theme,
      glassMode: _glassMode,
      reduceTransparency: _reduceTransparency,
      systemReduceTransparency: _systemReduceTransparency,
      tabs: [
        (
          label: '概览',
          icon: CupertinoIcons.chart_bar,
          builder: _sample(
            (context, data) => OverviewPage(
              data: data,
              onOpenSettings: () => PreviewTabs.select(context, _settingsTab),
              onOpenTrend: (metric) => _openTrend(context, metric),
              onOpenService: (category) => _openService(context, category),
            ),
          ),
        ),
        (
          label: '会话',
          icon: CupertinoIcons.chat_bubble_2,
          builder: (_) => ConversationsPage(store: _demo.chat),
        ),
        (
          label: '管理',
          icon: CupertinoIcons.square_grid_2x2,
          builder: _sample(
            (context, data) => ManagementPage(
              data: data,
              store: _demo,
              onOpenService: (category) => _openService(context, category),
            ),
          ),
        ),
        (
          label: '设置',
          icon: CupertinoIcons.gear,
          builder: _sample(
            (context, data) => PreviewSettingsPage(
              scenario: data.scenario,
              onOpenLogs: () => openManagedLogs(context, _demo),
              onScenarioSelected: _demo.selectScenario,
              onThemeSelected: (theme) => setState(() => _theme = theme),
              onGlassSelected: (mode) => setState(() => _glassMode = mode),
              onReduceTransparencyChanged: (value) =>
                  setState(() => _reduceTransparency = value),
            ),
          ),
        ),
      ],
    ),
  );
}
