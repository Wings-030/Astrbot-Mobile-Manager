// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_data.dart';

class ManagementPage extends StatelessWidget {
  const ManagementPage({
    super.key,
    required this.data,
    required this.onPluginEnabled,
  });

  final DemoSnapshot data;
  final void Function(String name, bool enabled) onPluginEnabled;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '管理',
    sections: [
      _services('消息平台', data.platforms),
      _services('模型提供商', data.providers),
      PreviewSection(
        title: '插件',
        rows: [
          if (data.plugins.isEmpty)
            const CupertinoListTile.notched(title: Text('暂无插件'))
          else
            for (final plugin in data.plugins)
              MergeSemantics(
                child: CupertinoListTile.notched(
                  title: Text(plugin.name),
                  trailing: SizedBox(
                    height: 48,
                    child: CupertinoSwitch(
                      value: plugin.enabled,
                      onChanged: !data.connected
                          ? null
                          : (enabled) => onPluginEnabled(plugin.name, enabled),
                    ),
                  ),
                ),
              ),
        ],
      ),
    ],
  );

  Widget _services(String title, List<DemoService> services) => PreviewSection(
    title: title,
    rows: [
      if (services.isEmpty)
        const CupertinoListTile.notched(title: Text('暂无服务'))
      else
        for (final service in services)
          CupertinoListTile.notched(
            title: Text(service.name),
            additionalInfo: Text(switch (service.status) {
              DemoServiceStatus.available => '可用',
              DemoServiceStatus.offline => '停用',
              DemoServiceStatus.failed => '异常',
            }),
          ),
    ],
  );
}
