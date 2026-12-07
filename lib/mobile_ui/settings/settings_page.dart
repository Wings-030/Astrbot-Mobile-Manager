// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/conversations_page.dart';
import '../demo/demo_account.dart';
import '../demo/demo_data.dart';
import '../demo/demo_store.dart';
import '../management/managed_catalog.dart';
import 'account_pages.dart';
import 'maintenance_pages.dart';
import 'server_page.dart';
import 'settings_index.dart';
import 'system_pages.dart';

class PreviewSettingsPage extends StatelessWidget {
  const PreviewSettingsPage({
    super.key,
    required this.scenario,
    required this.demo,
    required this.onScenarioSelected,
    required this.onThemeSelected,
    required this.onGlassSelected,
    required this.onReduceTransparencyChanged,
  });

  final DemoScenario scenario;
  final DemoStore demo;
  final ValueChanged<DemoScenario> onScenarioSelected;
  final ValueChanged<PreviewTheme> onThemeSelected;
  final ValueChanged<GlassMode> onGlassSelected;
  final ValueChanged<bool> onReduceTransparencyChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([demo.settings, demo.settings.account]),
    builder: (context, _) => _buildSettings(context),
  );

  Widget _buildSettings(BuildContext context) {
    final settings = demo.settings;
    return SettingsIndex(
      onThemeSelected: onThemeSelected,
      onGlassSelected: onGlassSelected,
      onReduceTransparencyChanged: onReduceTransparencyChanged,
      conversations: [
        PreviewRow(
          label: '会话与聊天',
          onTap: () => pushPreviewPage(
            context,
            title: '会话',
            builder: (_) => ConversationsPage(store: demo.chat),
          ),
        ),
        PreviewRow(
          label: '项目与工作区',
          onTap: () => openDemoProjects(context, demo.chat),
        ),
        PreviewRow(
          label: '历史会话',
          onTap: () => openDemoHistory(context, demo.chat),
        ),
      ],
      demoScenarios: [
        for (final option in DemoScenario.values)
          PreviewRow(
            label: switch (option) {
              DemoScenario.normal => '正常',
              DemoScenario.empty => '无数据',
              DemoScenario.degraded => '部分服务异常',
              DemoScenario.disconnected => '连接中断',
            },
            selected: option == scenario,
            onTap: () => onScenarioSelected(option),
          ),
        PreviewRow(
          label: '重置离线样例',
          onTap: () async {
            if (await confirmManagedAction(
                  context,
                  '重置离线样例？',
                  '将重建本次预览的会话、管理、连接、账号及维护样例。',
                  '重置',
                ) &&
                context.mounted) {
              onScenarioSelected(DemoScenario.normal);
            }
          },
        ),
      ],
      serverAndAccount: [
        PreviewRow(
          label: '服务器连接',
          value: settings.server == null ? '未配置' : settings.connection.label,
          onTap: () => openDemoServer(context, settings),
        ),
        PreviewRow(
          label: '账号',
          value: switch (settings.account.stage) {
            DemoSignIn.setup => '未初始化',
            DemoSignIn.password => '未登录',
            DemoSignIn.verification => '待验证',
            DemoSignIn.signedIn => settings.account.username,
          },
          onTap: () => openDemoAccount(context, settings),
        ),
      ],
      maintenance: [
        PreviewRow(label: '系统运行信息', onTap: () => openDemoSystem(context, demo)),
        PreviewRow(
          label: '存储',
          onTap: () => openDemoStorage(context, settings),
        ),
        PreviewRow(
          label: '诊断',
          onTap: () => openDemoDiagnostics(context, demo),
        ),
        PreviewRow(
          label: '备份',
          onTap: () => openDemoBackups(context, settings),
        ),
        PreviewRow(
          label: '更新',
          onTap: () => openDemoUpdates(context, settings),
        ),
        PreviewRow(
          label: '重启与升级恢复',
          onTap: () => openDemoRestart(context, settings),
        ),
      ],
      about: PreviewRow(
        label: '关于 Astrbot',
        onTap: () => openDemoAbout(context, settings),
      ),
    );
  }
}
