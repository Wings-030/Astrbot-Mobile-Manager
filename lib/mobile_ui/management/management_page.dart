// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_data.dart';
import '../demo/demo_management.dart';
import '../demo/demo_store.dart';
import '../settings/system_pages.dart';
import 'managed_catalog.dart';
import 'management_index.dart';
import 'plugin_pages.dart';
import 'service_category.dart';
import 'service_list_page.dart';

class DemoConfigurationPage extends StatelessWidget {
  const DemoConfigurationPage({
    super.key,
    required this.data,
    required this.store,
    required this.onOpenService,
  });

  final DemoSnapshot data;
  final DemoStore store;
  final ValueChanged<ServiceCategory> onOpenService;

  @override
  Widget build(BuildContext context) => ConfigurationIndex(
    profiles: _kind(context, store, ManagedKind.profile, label: '配置档案'),
    providers: _service(data, ServiceCategory.providers, onOpenService),
    platforms: _service(data, ServiceCategory.platforms, onOpenService),
    personas: _kind(context, store, ManagedKind.persona),
    agents: _kind(context, store, ManagedKind.agent),
    routes: _kind(context, store, ManagedKind.route, label: '会话路由'),
    system: PreviewRow(
      label: '系统配置',
      onTap: () => openDemoSystem(context, store),
    ),
  );
}

class DemoExtensionsPage extends StatelessWidget {
  const DemoExtensionsPage({
    super.key,
    required this.data,
    required this.store,
    required this.onOpenService,
    required this.onOpenWorkbench,
  });

  final DemoSnapshot data;
  final DemoStore store;
  final ValueChanged<ServiceCategory> onOpenService;
  final VoidCallback onOpenWorkbench;

  @override
  Widget build(BuildContext context) => ExtensionsIndex(
    pages: PreviewRow(
      label: '插件页面',
      leading: const Icon(CupertinoIcons.square_grid_2x2),
      onTap: onOpenWorkbench,
    ),
    installed: _service(data, ServiceCategory.plugins, onOpenService),
    market: PreviewRow(
      label: '插件市场',
      onTap: () => openPluginMarket(context, store.management),
    ),
    ai: [
      for (final kind in const [
        ManagedKind.mcp,
        ManagedKind.skill,
        ManagedKind.command,
        ManagedKind.tool,
      ])
        _kind(context, store, kind),
    ],
    automation: [
      for (final kind in const [
        ManagedKind.knowledge,
        ManagedKind.job,
        ManagedKind.template,
      ])
        _kind(context, store, kind),
    ],
  );
}

PreviewRow _kind(
  BuildContext context,
  DemoStore store,
  ManagedKind kind, {
  String? label,
}) => PreviewRow(
  label: label ?? kind.title,
  value: '${store.management.items(kind).length} 项',
  onTap: () => openManagedCatalog(context, store.management, kind),
);

PreviewRow _service(
  DemoSnapshot data,
  ServiceCategory category,
  ValueChanged<ServiceCategory> onOpenService,
) => PreviewRow(
  label: category == ServiceCategory.plugins ? '已安装插件' : category.title,
  value: category.summary(data),
  leading: ServiceIcon(category: category),
  onTap: () => onOpenService(category),
);
