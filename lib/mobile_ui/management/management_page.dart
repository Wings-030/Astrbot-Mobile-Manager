// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_data.dart';
import 'service_list_page.dart';

class ManagementPage extends StatelessWidget {
  const ManagementPage({
    super.key,
    required this.data,
    required this.onOpenService,
  });

  final DemoSnapshot data;
  final ValueChanged<ServiceCategory> onOpenService;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '管理',
    sections: [
      PreviewSection(
        title: '服务',
        rows: [
          for (final category in ServiceCategory.values)
            PreviewRow(
              label: category.title,
              value: category.summary(data),
              leading: ServiceIcon(category: category),
              onTap: () => onOpenService(category),
            ),
        ],
      ),
    ],
  );
}
