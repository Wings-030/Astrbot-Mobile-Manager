// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import 'service_category.dart';

class ManagementIndex extends StatelessWidget {
  const ManagementIndex({
    super.key,
    required this.serviceSummary,
    required this.onOpenService,
    required this.configuration,
    required this.extensions,
    required this.records,
    this.webUi,
  });

  final String Function(ServiceCategory) serviceSummary;
  final ValueChanged<ServiceCategory> onOpenService;
  final List<Widget> configuration;
  final List<Widget> extensions;
  final List<Widget> records;
  final PreviewRow? webUi;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '管理',
    sections: [
      PreviewSection(
        title: '服务',
        rows: [
          for (final category in ServiceCategory.values)
            PreviewRow(
              label: category == ServiceCategory.plugins
                  ? '已安装插件'
                  : category.title,
              value: serviceSummary(category),
              leading: ServiceIcon(category: category),
              onTap: () => onOpenService(category),
            ),
        ],
      ),
      PreviewSection(title: '配置与任务', rows: configuration),
      PreviewSection(title: '扩展', rows: extensions),
      PreviewSection(title: '运行记录', rows: records),
      if (webUi case final row?) PreviewSection(rows: [row]),
    ],
  );
}
