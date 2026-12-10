// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../data/management/plugin_workbench.dart';
import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../management/plugin_workbench_page.dart';

Future<void> openOverviewModuleSettings(
  BuildContext context,
  PluginWorkbench workbench,
) => pushPreviewPage(
  context,
  title: '编辑概览',
  builder: (_) => ListenableBuilder(
    listenable: workbench,
    builder: (context, _) => PreviewPage(
      title: '编辑概览',
      sections: [
        const PreviewSection(
          rows: [PreviewRow(label: '运行状态', value: '固定显示')],
        ),
        if (workbench.storageFailed) homeStorageFeedback(workbench),
        if (workbench.loadingPreferences)
          const PreviewSection(rows: [PreviewRow(label: '正在读取概览设置')]),
        if (workbench.preferencesReady)
          PreviewSection(
            rows: [
              for (final (index, setting) in workbench.modules.indexed)
                PreviewRow(
                  label: setting.module.label,
                  value: setting.visible ? '显示' : '隐藏',
                  onTap: workbench.saving
                      ? null
                      : () => _editModule(
                          context,
                          workbench,
                          setting.module,
                          index,
                        ),
                ),
            ],
          ),
        if (workbench.preferencesReady)
          PreviewSection(
            rows: [
              PreviewRow(
                label: '恢复默认布局',
                onTap: workbench.saving
                    ? null
                    : () => workbench.saveModules([]),
              ),
            ],
          ),
      ],
    ),
  ),
);

enum _ModuleAction { toggle, up, down }

Future<void> _editModule(
  BuildContext context,
  PluginWorkbench workbench,
  OverviewModule module,
  int index,
) async {
  final setting = workbench.modules[index];
  final action = await chatOptions(context, module.label, {
    _ModuleAction.toggle: setting.visible ? '隐藏模块' : '显示模块',
    if (index > 0) _ModuleAction.up: '上移',
    if (index < workbench.modules.length - 1) _ModuleAction.down: '下移',
  });
  if (action == null || !context.mounted) return;
  final next = workbench.modules.toList();
  final current = next.indexWhere((entry) => entry.module == module);
  switch (action) {
    case _ModuleAction.toggle:
      next[current] = (module: module, visible: !next[current].visible);
    case _ModuleAction.up:
      if (current == 0) return;
      next.insert(current - 1, next.removeAt(current));
    case _ModuleAction.down:
      if (current == next.length - 1) return;
      next.insert(current + 1, next.removeAt(current));
  }
  await workbench.saveModules(next);
}
