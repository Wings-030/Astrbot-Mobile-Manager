// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_data.dart';
import '../demo/demo_management.dart';
import '../demo/demo_store.dart';
import 'managed_catalog.dart';
import 'management_index.dart';
import 'operation_pages.dart';
import 'plugin_pages.dart';
import 'service_category.dart';
import 'service_list_page.dart';

class ManagementPage extends StatelessWidget {
  const ManagementPage({
    super.key,
    required this.data,
    required this.store,
    required this.onOpenService,
  });

  final DemoSnapshot data;
  final DemoStore store;
  final ValueChanged<ServiceCategory> onOpenService;

  PreviewRow _kind(BuildContext context, ManagedKind kind) => PreviewRow(
    label: kind == ManagedKind.profile ? '配置文件' : kind.title,
    value: '${store.management.items(kind).length} 项',
    onTap: () => openManagedCatalog(context, store.management, kind),
  );

  @override
  Widget build(BuildContext context) => ManagementIndex(
    serviceSummary: (category) => category.summary(data),
    onOpenService: onOpenService,
    configuration: [
      _kind(context, ManagedKind.profile),
      _kind(context, ManagedKind.route),
      _kind(context, ManagedKind.persona),
      _kind(context, ManagedKind.agent),
      _kind(context, ManagedKind.knowledge),
      _kind(context, ManagedKind.job),
      _kind(context, ManagedKind.template),
    ],
    extensions: [
      PreviewRow(
        label: '插件市场',
        onTap: () => openPluginMarket(context, store.management),
      ),
      PreviewRow(
        label: '插件视图',
        onTap: () => openPluginViews(context, store.management, store.chat),
      ),
      _kind(context, ManagedKind.command),
      _kind(context, ManagedKind.tool),
      _kind(context, ManagedKind.mcp),
      _kind(context, ManagedKind.skill),
    ],
    records: [
      PreviewRow(
        label: '统计',
        onTap: () => openManagedStatistics(context, store),
      ),
      PreviewRow(label: '日志', onTap: () => openManagedLogs(context, store)),
      PreviewRow(
        label: 'Trace',
        onTap: () => openManagedTraces(context, store.management),
      ),
    ],
  );
}
