// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_data.dart';

class PreviewSettingsPage extends StatelessWidget {
  const PreviewSettingsPage({
    super.key,
    required this.scenario,
    required this.onScenarioSelected,
  });

  final DemoScenario scenario;
  final ValueChanged<DemoScenario> onScenarioSelected;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '设置',
    sections: [
      PreviewSection(
        title: '离线样例',
        rows: [
          for (final option in DemoScenario.values)
            Semantics(
              selected: option == scenario,
              child: CupertinoListTile.notched(
                title: Text(switch (option) {
                  DemoScenario.normal => '正常',
                  DemoScenario.empty => '无数据',
                  DemoScenario.degraded => '部分服务异常',
                  DemoScenario.disconnected => '连接中断',
                }),
                trailing: option == scenario
                    ? const Icon(CupertinoIcons.checkmark, size: 20)
                    : null,
                onTap: () => onScenarioSelected(option),
              ),
            ),
        ],
      ),
    ],
  );
}
