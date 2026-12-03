// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_account.dart';
import '../demo/demo_data.dart';
import '../demo/demo_store.dart';
import '../management/managed_catalog.dart';
import 'account_pages.dart';
import 'maintenance_pages.dart';
import 'material_preview_page.dart';
import 'server_page.dart';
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

  Future<void> _pickTheme(BuildContext context, PreviewTheme current) async {
    final choice = await showCupertinoModalPopup<PreviewTheme>(
      context: context,
      barrierDismissible: true,
      semanticsDismissible: true,
      builder: (sheetContext) => SafeArea(
        minimum: const EdgeInsets.all(PreviewStyle.pageInset),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: PreviewStyle.tabMaxWidth),
          child: PreviewSection(
            title: '外观',
            rows: [
              for (final option in PreviewTheme.values)
                PreviewRow(
                  label: option.label,
                  selected: option == current,
                  onTap: () => Navigator.of(sheetContext).pop(option),
                ),
              PreviewRow(
                label: '取消',
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice != null && context.mounted) onThemeSelected(choice);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([demo.settings, demo.settings.account]),
    builder: (context, _) => _buildSettings(context),
  );

  Widget _buildSettings(BuildContext context) {
    final chrome = PreviewChrome.of(context);
    final settings = demo.settings;
    return PreviewPage(
      title: '设置',
      sections: [
        PreviewSection(
          title: '离线样例',
          rows: [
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
          ],
        ),
        PreviewSection(
          title: '外观与交互',
          rows: [
            PreviewRow(
              label: '外观',
              value: chrome.theme.label,
              onTap: () => _pickTheme(context, chrome.theme),
            ),
            MergeSemantics(
              child: PreviewRow(
                label: '减少透明度',
                detail: chrome.systemReduceTransparency ? '由系统开启' : null,
                trailing: SizedBox(
                  height: PreviewStyle.targetSize,
                  child: CupertinoSwitch(
                    key: const ValueKey('reduce-transparency'),
                    value:
                        chrome.reduceTransparency ||
                        chrome.systemReduceTransparency,
                    onChanged: chrome.systemReduceTransparency
                        ? null
                        : onReduceTransparencyChanged,
                  ),
                ),
              ),
            ),
            PreviewRow(
              label: '材质对照',
              onTap: () => pushPreviewPage(
                context,
                title: '材质对照',
                builder: (_) =>
                    MaterialPreviewPage(onSelected: onGlassSelected),
              ),
            ),
          ],
        ),
        PreviewSection(
          title: '服务器与账号',
          rows: [
            PreviewRow(
              label: '服务器连接',
              value: settings.server == null
                  ? '未配置'
                  : settings.connection.label,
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
        ),
        PreviewSection(
          title: '系统与维护',
          rows: [
            PreviewRow(
              label: '系统设置',
              onTap: () => openDemoSystem(context, demo),
            ),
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
        ),
        PreviewSection(
          title: '关于',
          rows: [
            PreviewRow(
              label: '关于 AstrBot Mobile',
              onTap: () => openDemoAbout(context, settings),
            ),
          ],
        ),
      ],
    );
  }
}
