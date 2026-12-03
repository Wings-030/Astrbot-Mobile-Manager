// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_data.dart';

enum ServiceCategory {
  platforms(
    '消息平台',
    CupertinoIcons.antenna_radiowaves_left_right,
    CupertinoColors.systemGreen,
  ),
  providers('模型提供商', CupertinoIcons.sparkles, CupertinoColors.systemBlue),
  plugins('插件', CupertinoIcons.square_grid_2x2, CupertinoColors.systemPurple);

  const ServiceCategory(this.title, this.icon, this.color);

  final String title;
  final IconData icon;
  final CupertinoDynamicColor color;

  String summary(DemoSnapshot data) => !data.hasSnapshot
      ? '暂无数据'
      : switch (this) {
          platforms => '${data.onlinePlatforms} 个在线',
          providers => '${data.availableProviders} 个可用',
          plugins => '${data.enabledPlugins} 个已启用',
        };
}

class ServiceIcon extends StatelessWidget {
  const ServiceIcon({super.key, required this.category});

  final ServiceCategory category;

  @override
  Widget build(BuildContext context) {
    final tone = category.color.resolveFrom(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.17),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(child: Icon(category.icon, color: tone, size: 17)),
      ),
    );
  }
}

class ServiceListPage extends StatelessWidget {
  const ServiceListPage({
    super.key,
    required this.category,
    required this.data,
    required this.onPluginEnabled,
  });

  final ServiceCategory category;
  final DemoSnapshot data;
  final void Function(String name, bool enabled) onPluginEnabled;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: category.title,
    sections: [
      PreviewSection(
        title: data.connected ? category.summary(data) : '最后已知状态',
        rows: !data.hasSnapshot
            ? const [PreviewRow(label: '暂无数据')]
            : switch (category) {
                ServiceCategory.platforms => _serviceRows(
                  data.platforms,
                  '在线',
                  '暂无消息平台',
                ),
                ServiceCategory.providers => _serviceRows(
                  data.providers,
                  '可用',
                  '暂无模型提供商',
                ),
                ServiceCategory.plugins => _pluginRows(),
              },
      ),
    ],
  );

  List<Widget> _serviceRows(
    List<DemoService> services,
    String available,
    String empty,
  ) => [
    if (services.isEmpty)
      PreviewRow(label: empty)
    else
      for (final service in services)
        PreviewRow(
          label: service.name,
          value: switch (service.status) {
            DemoServiceStatus.available => available,
            DemoServiceStatus.offline => '停用',
            DemoServiceStatus.failed => '异常',
          },
        ),
  ];

  List<Widget> _pluginRows() => [
    if (data.plugins.isEmpty)
      const PreviewRow(label: '暂无插件')
    else
      for (final plugin in data.plugins)
        MergeSemantics(
          child: PreviewRow(
            label: plugin.name,
            trailing: SizedBox(
              height: PreviewStyle.targetSize,
              child: CupertinoSwitch(
                value: plugin.enabled,
                onChanged: data.connected
                    ? (enabled) => onPluginEnabled(plugin.name, enabled)
                    : null,
              ),
            ),
          ),
        ),
  ];
}
