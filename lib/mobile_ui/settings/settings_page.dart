// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_data.dart';
import 'material_preview_page.dart';

class PreviewSettingsPage extends StatelessWidget {
  const PreviewSettingsPage({
    super.key,
    required this.scenario,
    required this.onScenarioSelected,
    required this.onThemeSelected,
    required this.onGlassSelected,
    required this.onReduceTransparencyChanged,
    required this.onOpenLogs,
  });

  final DemoScenario scenario;
  final ValueChanged<DemoScenario> onScenarioSelected;
  final ValueChanged<PreviewTheme> onThemeSelected;
  final ValueChanged<GlassMode> onGlassSelected;
  final ValueChanged<bool> onReduceTransparencyChanged;
  final VoidCallback onOpenLogs;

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
  Widget build(BuildContext context) {
    final chrome = PreviewChrome.of(context);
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
          title: '诊断',
          rows: [PreviewRow(label: '查看与导出日志', onTap: onOpenLogs)],
        ),
      ],
    );
  }
}
