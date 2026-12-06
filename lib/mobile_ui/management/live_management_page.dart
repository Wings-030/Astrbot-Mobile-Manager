// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../overview/activity_metric.dart';
import '../overview/live_activity_trend_page.dart';
import '../overview/live_log_page.dart';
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
  LiveResource.views => openPluginAdministration(
    context,
    session,
    PluginAdmin.pages,
    openPluginView: onOpenPluginView,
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

class LiveManagementPage extends StatelessWidget {
  const LiveManagementPage({
    super.key,
    required this.session,
    required this.onOpenWebUi,
    this.onOpenPluginView,
  });

  final DashboardSession session;
  final VoidCallback onOpenWebUi;
  final void Function(String plugin, String view)? onOpenPluginView;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.authenticated) {
        return const DashboardSignInPrompt(title: '管理');
      }
      PreviewRow row(LiveResource resource) => PreviewRow(
        label: resource.title,
        onTap: () => openLiveResource(
          context,
          session,
          resource,
          onOpenPluginView: onOpenPluginView,
        ),
      );
      return ManagementIndex(
        serviceSummary: (category) =>
            overviewServiceSummary(session.overview, category),
        onOpenService: (category) => openLiveResource(
          context,
          session,
          LiveResource.service(category),
          onOpenPluginView: onOpenPluginView,
        ),
        configuration: [
          PreviewRow(
            label: '系统配置',
            onTap: () =>
                openCoreAdministration(context, session, CoreAdmin.system),
          ),
          row(LiveResource.profiles),
          row(LiveResource.routes),
          row(LiveResource.personas),
          row(LiveResource.agents),
          row(LiveResource.knowledge),
          row(LiveResource.jobs),
          row(LiveResource.templates),
        ],
        extensions: [
          row(LiveResource.market),
          row(LiveResource.views),
          row(LiveResource.commands),
          row(LiveResource.tools),
          row(LiveResource.mcp),
          row(LiveResource.skills),
        ],
        records: [
          PreviewRow(
            label: '统计',
            onTap: () => pushPreviewPage(
              context,
              title: '统计',
              builder: (context) => PreviewPage(
                title: '统计',
                sections: [
                  PreviewSection(
                    rows: [
                      for (final metric in ActivityMetric.values)
                        PreviewRow(
                          label: metric.trendTitle,
                          onTap: () => pushPreviewPage(
                            context,
                            title: metric.trendTitle,
                            builder: (_) => LiveActivityTrendPage(
                              session: session,
                              metric: metric,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          PreviewRow(label: '日志', onTap: () => openLiveLogs(context, session)),
          row(LiveResource.traces),
        ],
        webUi: PreviewRow(
          label: '打开 WebUI',
          onTap: session.online && session.profile.canOpenWebUi
              ? onOpenWebUi
              : null,
        ),
      );
    },
  );
}
