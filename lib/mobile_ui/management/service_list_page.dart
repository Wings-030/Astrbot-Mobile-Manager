// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_data.dart';
import '../demo/demo_management.dart';
import 'managed_catalog.dart';
import 'managed_form.dart';
import 'plugin_pages.dart';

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
    required this.store,
  });

  final ServiceCategory category;
  final DemoSnapshot data;
  final DemoManagementStore store;

  ManagedKind get _kind => switch (category) {
    ServiceCategory.platforms => ManagedKind.platform,
    ServiceCategory.providers => ManagedKind.provider,
    ServiceCategory.plugins => ManagedKind.plugin,
  };

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: _kind.title,
    sections: [
      PreviewSection(
        title: data.connected ? category.summary(data) : '最后已知状态',
        rows: [
          if (_entries.isEmpty)
            PreviewRow(label: !data.hasSnapshot ? '暂无数据' : '暂无${_kind.item}'),
          for (final entry in _entries)
            PreviewRow(
              key: ValueKey(entry.id),
              label: entry.name,
              detail: managedSummary(store, entry),
              value: category == ServiceCategory.plugins
                  ? null
                  : managedStatus(entry),
              trailing: category != ServiceCategory.plugins
                  ? null
                  : SizedBox(
                      height: PreviewStyle.targetSize,
                      child: Semantics(
                        label: '启用${entry.name}',
                        child: CupertinoSwitch(
                          value: entry.enabled,
                          onChanged: data.connected
                              ? (enabled) => store.setEnabled(entry.id, enabled)
                              : null,
                        ),
                      ),
                    ),
              onTap: () => openManagedDetail(context, store, entry),
            ),
        ],
      ),
      PreviewSection(
        rows: [
          if (category != ServiceCategory.plugins)
            PreviewRow(
              label: '新建${_kind.item}',
              onTap: store.connected
                  ? () async {
                      final item = await editManagedItem(context, store, _kind);
                      if (item != null && context.mounted) {
                        await openManagedDetail(context, store, item);
                      }
                    }
                  : null,
            ),
          if (category == ServiceCategory.providers)
            PreviewRow(
              label: '模型源',
              onTap: () =>
                  openManagedCatalog(context, store, ManagedKind.source),
            ),
          if (category == ServiceCategory.platforms) ...[
            PreviewRow(label: '平台统计', onTap: () => _openPlatformStats(context)),
            PreviewRow(
              label: '发送测试消息',
              onTap: store.connected && _entries.isNotEmpty
                  ? () async {
                      final platform = await chatOptions(context, '选择平台', {
                        for (final entry in _entries) entry.id: entry.name,
                      });
                      if (platform == null || !context.mounted) return;
                      final entry = store.item(platform);
                      if (entry != null) {
                        await sendManagedTestMessage(context, store, entry);
                      }
                    }
                  : null,
            ),
          ],
          if (category == ServiceCategory.plugins) ...[
            PreviewRow(
              label: '插件市场',
              onTap: () => openPluginMarket(context, store),
            ),
            PreviewRow(
              label: '从来源安装',
              onTap: store.connected
                  ? () => installPluginFromSource(context, store)
                  : null,
            ),
            PreviewRow(
              label: '加载失败',
              value:
                  '${store.items(ManagedKind.plugin).where((item) => item.failed).length}',
              onTap: () => openFailedPlugins(context, store),
            ),
          ],
        ],
      ),
    ],
  );

  Iterable<ManagedItem> get _entries => store
      .items(_kind)
      .where((entry) => _kind != ManagedKind.plugin || !entry.failed);

  Future<void> _openPlatformStats(BuildContext context) => pushPreviewPage(
    context,
    title: '平台统计',
    builder: (_) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => PreviewPage(
        title: '平台统计',
        sections: [
          PreviewSection(
            rows: [
              PreviewRow(
                label: '在线平台',
                value:
                    '${store.services(ManagedKind.platform).where((entry) => entry.status == DemoServiceStatus.available).length} / ${_entries.length}',
              ),
              for (final entry in _entries)
                PreviewRow(
                  label: entry.name,
                  detail: managedStatus(entry),
                  value:
                      '${store.logs.where((log) => log.source == ManagedKind.platform.title && log.message.contains(entry.name)).length} 条事件',
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
