// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';

class ConfigurationIndex extends StatelessWidget {
  const ConfigurationIndex({
    super.key,
    required this.profiles,
    required this.providers,
    required this.platforms,
    required this.personas,
    required this.agents,
    required this.routes,
    required this.system,
  });

  final PreviewRow profiles;
  final PreviewRow providers;
  final PreviewRow platforms;
  final PreviewRow personas;
  final PreviewRow agents;
  final PreviewRow routes;
  final PreviewRow system;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '配置',
    sections: [
      PreviewSection(rows: [profiles]),
      PreviewSection(
        title: '接入与智能体',
        rows: [providers, platforms, personas, agents],
      ),
      PreviewSection(title: '高级配置', rows: [routes, system]),
    ],
  );
}

class ExtensionsIndex extends StatelessWidget {
  const ExtensionsIndex({
    super.key,
    required this.pages,
    required this.installed,
    required this.market,
    required this.ai,
    required this.automation,
  });

  final PreviewRow pages;
  final PreviewRow installed;
  final PreviewRow market;
  final List<PreviewRow> ai;
  final List<PreviewRow> automation;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '扩展',
    sections: [
      PreviewSection(title: '插件工作台', rows: [pages]),
      PreviewSection(title: '插件管理', rows: [installed, market]),
      PreviewSection(title: 'AI 扩展', rows: ai),
      PreviewSection(title: '知识与自动化', rows: automation),
    ],
  );
}
