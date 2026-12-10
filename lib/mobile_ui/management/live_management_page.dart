// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../overview/overview_page.dart';
import '../settings/live_maintenance_page.dart';
import 'live_content_page.dart';
import 'live_core_management_page.dart';
import 'live_extension_page.dart';
import 'live_plugin_management_page.dart';
import 'management_index.dart';
import 'service_category.dart';

enum LiveResource {
  platforms('消息平台'),
  providers('模型提供商'),
  plugins('已安装插件'),
  profiles('配置档案'),
  routes('会话路由'),
  personas('人格'),
  agents('子代理'),
  knowledge('知识库'),
  jobs('计划任务'),
  templates('文转图'),
  market('插件市场'),
  views('插件页面'),
  commands('命令'),
  tools('工具'),
  mcp('MCP'),
  skills('Skills'),
  traces('Trace');

  const LiveResource(this.title);
  final String title;

  static LiveResource service(ServiceCategory category) => switch (category) {
    ServiceCategory.platforms => platforms,
    ServiceCategory.providers => providers,
    ServiceCategory.plugins => plugins,
  };
}

Future<void> openLiveResource(
  BuildContext context,
  DashboardSession session,
  LiveResource resource, {
  void Function(String plugin, String view)? onOpenPluginView,
  VoidCallback? onOpenWebUi,
}) => switch (resource) {
  LiveResource.platforms => openCoreAdministration(
    context,
    session,
    CoreAdmin.bots,
  ),
  LiveResource.providers => openCoreAdministration(
    context,
    session,
    CoreAdmin.providers,
  ),
  LiveResource.profiles => openCoreAdministration(
    context,
    session,
    CoreAdmin.profiles,
  ),
  LiveResource.routes => openCoreAdministration(
    context,
    session,
    CoreAdmin.routes,
  ),
  LiveResource.commands => openCoreAdministration(
    context,
    session,
    CoreAdmin.commands,
  ),
  LiveResource.tools => openCoreAdministration(
    context,
    session,
    CoreAdmin.tools,
  ),
  LiveResource.plugins => openPluginAdministration(
    context,
    session,
    PluginAdmin.installed,
    openPluginView: onOpenPluginView,
  ),
  LiveResource.market => openPluginAdministration(
    context,
    session,
    PluginAdmin.market,
    openPluginView: onOpenPluginView,
  ),
  LiveResource.views => openLivePluginWorkbench(
    context,
    session,
    onOpenPluginView: onOpenPluginView,
    onOpenWebUi: onOpenWebUi,
  ),
  LiveResource.personas => openLiveExtensions(
    context,
    session,
    ExtensionAdmin.personas,
  ),
  LiveResource.agents => openLiveExtensions(
    context,
    session,
    ExtensionAdmin.agents,
  ),
  LiveResource.jobs => openLiveExtensions(
    context,
    session,
    ExtensionAdmin.jobs,
  ),
  LiveResource.templates => openLiveExtensions(
    context,
    session,
    ExtensionAdmin.templates,
  ),
  LiveResource.mcp => openLiveExtensions(context, session, ExtensionAdmin.mcp),
  LiveResource.knowledge => openLiveContent(context, session, skills: false),
  LiveResource.skills => openLiveContent(context, session, skills: true),
  LiveResource.traces => openLiveMaintenance(
    context,
    session,
    MaintenanceArea.traces,
  ),
};

class LiveConfigurationPage extends StatelessWidget {
  const LiveConfigurationPage({super.key, required this.session});

  final DashboardSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.authenticated) {
        return const DashboardSignInPrompt(title: '配置');
      }
      return ConfigurationIndex(
        profiles: _resourceRow(context, session, LiveResource.profiles),
        providers: _resourceRow(context, session, LiveResource.providers),
        platforms: _resourceRow(context, session, LiveResource.platforms),
        personas: _resourceRow(context, session, LiveResource.personas),
        agents: _resourceRow(context, session, LiveResource.agents),
        routes: _resourceRow(context, session, LiveResource.routes),
        system: PreviewRow(
          label: '系统配置',
          onTap: () =>
              openCoreAdministration(context, session, CoreAdmin.system),
        ),
      );
    },
  );
}

class LiveExtensionsPage extends StatelessWidget {
  const LiveExtensionsPage({
    super.key,
    required this.session,
    this.onOpenPluginView,
    this.onOpenWebUi,
  });

  final DashboardSession session;
  final void Function(String plugin, String view)? onOpenPluginView;
  final VoidCallback? onOpenWebUi;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.authenticated) {
        return const DashboardSignInPrompt(title: '扩展');
      }
      PreviewRow row(LiveResource resource) => _resourceRow(
        context,
        session,
        resource,
        onOpenPluginView: onOpenPluginView,
        onOpenWebUi: onOpenWebUi,
      );
      return ExtensionsIndex(
        pages: row(LiveResource.views),
        installed: row(LiveResource.plugins),
        market: row(LiveResource.market),
        ai: [
          row(LiveResource.mcp),
          row(LiveResource.skills),
          row(LiveResource.commands),
          row(LiveResource.tools),
        ],
        automation: [
          row(LiveResource.knowledge),
          row(LiveResource.jobs),
          row(LiveResource.templates),
        ],
      );
    },
  );
}

PreviewRow _resourceRow(
  BuildContext context,
  DashboardSession session,
  LiveResource resource, {
  void Function(String plugin, String view)? onOpenPluginView,
  VoidCallback? onOpenWebUi,
}) {
  final category = switch (resource) {
    LiveResource.platforms => ServiceCategory.platforms,
    LiveResource.providers => ServiceCategory.providers,
    LiveResource.plugins => ServiceCategory.plugins,
    _ => null,
  };
  return PreviewRow(
    label: resource.title,
    value: category == null
        ? null
        : overviewServiceSummary(session.overview, category),
    leading: category != null
        ? ServiceIcon(category: category)
        : resource == LiveResource.views
        ? const Icon(CupertinoIcons.square_grid_2x2)
        : null,
    onTap: () => openLiveResource(
      context,
      session,
      resource,
      onOpenPluginView: onOpenPluginView,
      onOpenWebUi: onOpenWebUi,
    ),
  );
}
