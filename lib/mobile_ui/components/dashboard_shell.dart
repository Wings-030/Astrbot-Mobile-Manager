// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'preview_style.dart';
import 'preview_tabs.dart';

enum DashboardTab {
  overview('概览', CupertinoIcons.house),
  configuration('配置', CupertinoIcons.slider_horizontal_3),
  extensions('扩展', CupertinoIcons.square_grid_2x2),
  more('更多', CupertinoIcons.ellipsis);

  const DashboardTab(this.label, this.icon);

  final String label;
  final IconData icon;

  void select(BuildContext context) => PreviewTabs.select(context, index);
}

class DashboardShell extends StatefulWidget {
  const DashboardShell({
    super.key,
    required this.overview,
    required this.configuration,
    required this.extensions,
    required this.more,
    required this.theme,
    required this.glassMode,
    required this.reduceTransparency,
    this.initialTab = DashboardTab.overview,
    this.onTabSelected,
  });

  final WidgetBuilder overview;
  final WidgetBuilder configuration;
  final WidgetBuilder extensions;
  final WidgetBuilder more;
  final PreviewTheme theme;
  final GlassMode glassMode;
  final bool reduceTransparency;
  final DashboardTab initialTab;
  final ValueChanged<DashboardTab>? onTabSelected;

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
      initialTab: widget.initialTab.index,
      onTabSelected: (index) =>
          widget.onTabSelected?.call(DashboardTab.values[index]),
      tabs: [
        for (final tab in DashboardTab.values)
          (
            label: tab.label,
            icon: tab.icon,
            builder: switch (tab) {
              DashboardTab.overview => widget.overview,
              DashboardTab.configuration => widget.configuration,
              DashboardTab.extensions => widget.extensions,
              DashboardTab.more => widget.more,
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
