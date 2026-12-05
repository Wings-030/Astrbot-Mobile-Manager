// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'preview_style.dart';
import 'preview_tabs.dart';

class DashboardShell extends StatefulWidget {
  const DashboardShell({
    super.key,
    required this.tabs,
    required this.theme,
    required this.glassMode,
    required this.reduceTransparency,
    this.navigationKey,
    this.initialTab = 0,
    this.onTabSelected,
  });

  final List<PreviewTab> tabs;
  final PreviewTheme theme;
  final GlassMode glassMode;
  final bool reduceTransparency;
  final Key? navigationKey;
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
      key: widget.navigationKey,
      initialTab: widget.initialTab,
      onTabSelected: widget.onTabSelected,
      tabs: widget.tabs,
      theme: widget.theme,
      glassMode: widget.glassMode,
      reduceTransparency: widget.reduceTransparency,
      systemReduceTransparency: _systemReduceTransparency,
    ),
  );
}
