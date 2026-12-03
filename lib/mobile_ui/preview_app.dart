// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import 'conversations/conversations_page.dart';
import 'demo/demo_store.dart';
import 'management/management_page.dart';
import 'overview/overview_page.dart';
import 'settings/settings_page.dart';

class MobilePreviewApp extends StatefulWidget {
  const MobilePreviewApp({super.key});

  @override
  State<MobilePreviewApp> createState() => _MobilePreviewAppState();
}

class _MobilePreviewAppState extends State<MobilePreviewApp> {
  final _demo = DemoStore();
  int _tab = 0;

  @override
  void dispose() {
    _demo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoApp(
    title: 'AstrBot Mobile 预览',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalCupertinoLocalizations.delegates,
    home: CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: ListenableBuilder(
        listenable: _demo,
        builder: (context, _) {
          final data = _demo.snapshot;
          final tabLabelHeight = MediaQuery.textScalerOf(context).scale(12);
          return Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: [
                    OverviewPage(data: data),
                    ConversationsPage(sessions: data.sessions),
                    ManagementPage(
                      data: data,
                      onPluginEnabled: _demo.setPluginEnabled,
                    ),
                    PreviewSettingsPage(
                      scenario: data.scenario,
                      onScenarioSelected: _demo.selectScenario,
                    ),
                  ],
                ),
              ),
              CupertinoTabBar(
                backgroundColor:
                    CupertinoColors.secondarySystemGroupedBackground,
                currentIndex: _tab,
                height: 42 + tabLabelHeight,
                onTap: (index) => setState(() => _tab = index),
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(CupertinoIcons.chart_bar),
                    label: '概览',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(CupertinoIcons.chat_bubble_2),
                    label: '会话',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(CupertinoIcons.square_grid_2x2),
                    label: '管理',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(CupertinoIcons.gear),
                    label: '设置',
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}
