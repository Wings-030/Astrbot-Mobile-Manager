// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import 'material_preview_page.dart';

class SettingsIndex extends StatelessWidget {
  const SettingsIndex({
    super.key,
    required this.onThemeSelected,
    required this.onGlassSelected,
    required this.onReduceTransparencyChanged,
    required this.conversations,
    required this.serverAndAccount,
    required this.maintenance,
    required this.about,
    this.webUi,
    this.demoScenarios,
  });

  final ValueChanged<PreviewTheme> onThemeSelected;
  final ValueChanged<GlassMode> onGlassSelected;
  final ValueChanged<bool> onReduceTransparencyChanged;
  final List<PreviewRow> conversations;
  final List<Widget> serverAndAccount;
  final List<Widget> maintenance;
  final PreviewRow about;
  final PreviewRow? webUi;
  final List<Widget>? demoScenarios;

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
      title: '更多',
      sections: [
        PreviewSection(title: '服务器与账号', rows: serverAndAccount),
        PreviewSection(title: '会话', rows: conversations),
        PreviewSection(title: '系统维护', rows: maintenance),
        if (webUi case final row?) PreviewSection(rows: [row]),
        if (demoScenarios case final rows?)
          PreviewSection(title: '离线样例', rows: rows),
        PreviewSection(
          title: '应用设置',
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
            about,
          ],
        ),
      ],
    );
  }
}
