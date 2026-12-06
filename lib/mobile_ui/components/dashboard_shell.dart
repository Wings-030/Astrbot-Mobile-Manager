// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'preview_style.dart';
import 'preview_tabs.dart';

enum DashboardTab {
  overview('概览', CupertinoIcons.chart_bar),
  conversations('会话', CupertinoIcons.chat_bubble_2),
  management('管理', CupertinoIcons.square_grid_2x2),
  settings('设置', CupertinoIcons.gear);

  const DashboardTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

class DashboardShell extends StatefulWidget {
  const DashboardShell({
    super.key,
    required this.overview,
    required this.conversations,
    required this.management,
    required this.settings,
    required this.theme,
    required this.glassMode,
    required this.reduceTransparency,
    this.initialTab = 0,
    this.onTabSelected,
  });

  final WidgetBuilder overview;
  final WidgetBuilder conversations;
  final WidgetBuilder management;
  final WidgetBuilder settings;
  final PreviewTheme theme;
  final GlassMode glassMode;
  final bool reduceTransparency;
  final int initialTab;
  final ValueChanged<int>? onTabSelected;

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  bool _systemReduceTransparency = false;
  StreamSubscription<Object?>? _transparencyEvents;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoApp(
    title: 'Astrbot',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalCupertinoLocalizations.delegates,
    theme: CupertinoThemeData(brightness: widget.theme.brightness),
    home: PreviewTabs(
      initialTab: widget.initialTab,
      onTabSelected: widget.onTabSelected,
      tabs: [
        for (final tab in DashboardTab.values)
          (
            label: tab.label,
            icon: tab.icon,
            builder: switch (tab) {
              DashboardTab.overview => widget.overview,
              DashboardTab.conversations => widget.conversations,
              DashboardTab.management => widget.management,
              DashboardTab.settings => widget.settings,
            },
          ),
      ],
      theme: widget.theme,
      glassMode: widget.glassMode,
      reduceTransparency: widget.reduceTransparency,
      systemReduceTransparency: _systemReduceTransparency,
    ),
  );
}
