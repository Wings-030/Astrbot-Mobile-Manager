// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../data/management/plugin_workbench.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../conversations/chat_extras.dart';
import '../conversations/chat_page.dart';
import '../demo/demo_chat.dart';
import '../demo/demo_management.dart';
import 'managed_catalog.dart';
import 'managed_form.dart';
import 'plugin_workbench_page.dart';

Future<void> openPluginMarket(
  BuildContext context,
  DemoManagementStore store,
) => pushPreviewPage(
  context,
  title: '插件市场',
  builder: (_) => _PluginMarket(store),
);

Future<void> openFailedPlugins(
  BuildContext context,
  DemoManagementStore store,
) => pushPreviewPage(
  context,
  title: '加载失败',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final entries = store
          .items(ManagedKind.plugin)
          .where((item) => item.failed);
      return PreviewPage(
        title: '加载失败',
        sections: [
          PreviewSection(
            rows: [
              if (entries.isEmpty) const PreviewRow(label: '暂无加载失败的插件'),
              for (final entry in entries)
                PreviewRow(
                  label: entry.name,
                  detail: entry.result,
                  onTap: () => openManagedDetail(context, store, entry),
                ),
            ],
          ),
        ],
      );
    },
  ),
);

class _PluginMarket extends StatefulWidget {
  const _PluginMarket(this.store);
  final DemoManagementStore store;

  @override
  State<_PluginMarket> createState() => _PluginMarketState();
}

class _PluginMarketState extends State<_PluginMarket> {
  String _query = '';
  String _category = '全部';
  DemoManagementStore get _store => widget.store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final source = _store.item(_store.marketSource ?? 0);
      final catalog = source?.field<String>('catalog') ?? '全部';
      final entries = demoMarket.where(
        (entry) =>
            (_category == '全部' || entry.category == _category) &&
            (catalog == '全部' || entry.category == catalog) &&
            '${entry.name} ${entry.detail}'.contains(_query.trim()),
      );
      return PreviewPage(
        title: '插件市场',
        sections: [
          CupertinoSearchTextField(
            key: const ValueKey('plugin-query'),
            placeholder: '搜索插件',
            padding: const EdgeInsets.all(PreviewStyle.pageInset - 2),
            onChanged: (text) => setState(() => _query = text),
          ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '分类',
                value: _category,
                onTap: () async {
                  final choice = await chatOptions(context, '分类', {
                    for (final name in ['全部', '生产力', '资讯']) name: name,
                  });
                  if (choice != null && mounted) {
                    setState(() => _category = choice);
                  }
                },
              ),
              PreviewRow(
                label: '市场源',
                value: source?.name ?? '内置市场',
                onTap: () => openManagedCatalog(
                  context,
                  _store,
                  ManagedKind.marketSource,
                ),
              ),
            ],
          ),
          PreviewSection(
            rows: [
              if (entries.isEmpty) const PreviewRow(label: '没有匹配的插件'),
              for (final entry in entries)
                PreviewRow(
                  label: entry.name,
                  detail: entry.detail,
                  onTap: () => _openMarketDetail(
                    context,
                    _store,
                    entry,
                    source?.name ?? entry.source,
                  ),
                ),
            ],
          ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '从来源安装',
                onTap: _store.connected
                    ? () => installPluginFromSource(context, _store)
                    : null,
              ),
            ],
          ),
        ],
      );
    },
  );
}

Future<void> _openMarketDetail(
  BuildContext context,
  DemoManagementStore store,
  MarketPlugin sample,
  String source,
) => pushPreviewPage(
  context,
  title: sample.name,
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final installed = store
          .items(ManagedKind.plugin)
          .where((entry) => entry.name == sample.name)
          .firstOrNull;
      return PreviewPage(
        title: sample.name,
        sections: [
          PreviewSection(
            rows: [
              ManagedFeedback(sample.detail),
              PreviewRow(label: '分类', value: sample.category),
              PreviewRow(label: '来源', detail: source),
              PreviewRow(
                label: '检查兼容性',
                onTap: () =>
                    showManagedResult(context, '兼容性检查', '该市场样例可在离线预览中安装。'),
              ),
            ],
          ),
          PreviewSection(
            rows: [
              if (installed == null)
                PreviewRow(
                  label: '安装样例',
                  onTap: store.connected
                      ? () async {
                          if (store.installPlugin(sample.name, source)) {
                            await showManagedResult(
                              context,
                              '安装完成',
                              '可在已安装插件中配置并启用。',
                            );
                          }
                        }
                      : null,
                )
              else
                PreviewRow(
                  label: '打开已安装详情',
                  value: managedStatus(installed),
                  onTap: () => openManagedDetail(context, store, installed),
                ),
            ],
          ),
        ],
      );
    },
  ),
);

Future<void> installPluginFromSource(
  BuildContext context,
  DemoManagementStore store,
) async {
  final source = await chatOptions(context, '安装来源', {
    'GitHub': 'GitHub 仓库',
    'Git': 'Git 仓库',
    'URL': '链接',
    '本地样例': '本地样例包',
  });
  if (source == null || !context.mounted) return;
  final sample = source == '本地样例'
      ? '本地摘录'
      : await chatText(
          context,
          '样例来源',
          initial: source == 'GitHub'
              ? 'https://github.com/demo/astrbot-sample'
              : 'https://plugins.example.invalid/astrbot-sample',
        );
  if (sample == null || !context.mounted) return;
  final uri = Uri.tryParse(sample);
  final path =
      uri?.pathSegments.where((part) => part.isNotEmpty).toList() ?? [];
  final valid = switch (source) {
    '本地样例' => true,
    'GitHub' =>
      isDemoUrl(sample) && uri?.host == 'github.com' && path.length == 2,
    _ => isDemoUrl(sample) && path.isNotEmpty,
  };
  if (!valid) {
    await showManagedResult(context, '安装失败', '样例来源地址格式无效，请检查后重试。');
    return;
  }
  final name = source == '本地样例'
      ? sample
      : path.last.replaceFirst(RegExp(r'\.(git|zip)$'), '');
  final installed = store.installPlugin(name, source);
  await showManagedResult(
    context,
    installed ? '安装完成' : '安装未开始',
    installed ? '「$name」已加入已安装插件。' : '已安装同名插件，或当前连接已中断。',
  );
}

List<Widget> pluginSections(
  BuildContext context,
  DemoManagementStore store,
  ManagedItem entry,
) => [
  PreviewSection(
    title: '插件信息',
    rows: [
      PreviewRow(label: '版本', value: 'v1.${entry.version - 1}'),
      PreviewRow(
        label: '安装来源',
        value: entry.origin,
        onTap: store.connected
            ? () async {
                final origin = await chatOptions(context, '切换样例来源', {
                  for (final source in ['内置市场', 'GitHub', 'Git', 'URL', '本地样例'])
                    source: source,
                });
                if (origin != null && context.mounted) {
                  store.setPluginOrigin(entry.id, origin);
                }
              }
            : null,
      ),
      PreviewRow(
        label: '插件说明',
        onTap: () => openChatDocument(
          context,
          '插件说明',
          '# ${entry.name}\n\n'
              '${demoMarket.where((sample) => sample.name == entry.name).firstOrNull?.detail ?? '可在离线预览中查看配置、重载和更新。'}',
        ),
      ),
      PreviewRow(
        label: '版本变更',
        onTap: () => openChatDocument(
          context,
          '版本变更',
          'v1.0 · 样例初始版本\n${entry.version > 1 ? 'v1.${entry.version - 1} · 更新样例配置与视图。' : ''}',
        ),
      ),
      PreviewRow(
        label: '重载插件',
        onTap: store.connected ? () => store.reloadPlugin(entry.id) : null,
      ),
      PreviewRow(
        label: '更新样例版本',
        onTap: store.connected
            ? () => store.reloadPlugin(entry.id, update: true)
            : null,
      ),
      if (!entry.failed)
        PreviewRow(
          label: '打开插件页面样例',
          onTap: () => _openStandalone(context, store, entry.id),
        ),
    ],
  ),
  PreviewSection(
    title: '配置文件',
    rows: [
      if (store.pluginFiles(entry.id).isEmpty)
        const PreviewRow(label: '暂无附加配置'),
      PreviewRow(
        label: '添加样例配置文件',
        onTap:
            store.connected &&
                !store.pluginFiles(entry.id).contains('review.json')
            ? () =>
                  store.togglePluginFile(entry.id, 'review.json', remove: false)
            : null,
      ),
      for (final file in store.pluginFiles(entry.id))
        PreviewRow(
          label: file,
          onTap: () async {
            final action = await chatOptions(context, file, {
              true: '预览内容',
              if (store.connected) false: '移除文件',
            });
            if (!context.mounted) return;
            if (action == true) {
              await openChatDocument(
                context,
                file,
                '{ "notify": true, "keywords": ["检查"] }',
              );
            } else if (action == false &&
                await confirmManagedAction(
                  context,
                  '移除配置文件？',
                  '此配置文件将从该插件移除。',
                  '移除',
                ) &&
                context.mounted) {
              store.togglePluginFile(entry.id, file, remove: true);
            }
          },
        ),
    ],
  ),
];

Future<void> openDemoPluginWorkbench(
  BuildContext context,
  DemoManagementStore store,
  DemoChatStore chat,
  PluginWorkbench workbench,
) => openPluginWorkbench(
  context,
  workbench,
  onOpenPage: (context, page) => openDemoPluginPage(context, store, page),
  extraSections: (context) => [
    PreviewSection(
      title: '扩展示例',
      rows: [
        PreviewRow(
          label: ManagedKind.alkaidCollection.title,
          onTap: () =>
              openManagedCatalog(context, store, ManagedKind.alkaidCollection),
        ),
        PreviewRow(
          label: '聊天卡片样例',
          onTap: () => _openChatPreview(context, chat),
        ),
        PreviewRow(
          label: '聊天工作台样例',
          onTap: () async {
            final session = chat.sessions.firstOrNull ?? chat.createSession();
            final target = await chatOptions(context, '选择会话', {
              for (final entry in chat.sessions) entry.id: entry.title,
            });
            if (target != null &&
                context.mounted &&
                chat.session(target) != null) {
              await openChatWorkbench(context, chat, target);
            } else if (context.mounted && chat.session(session.id) == null) {
              await showManagedResult(context, '会话已移除', '返回会话列表后可重新创建。');
            }
          },
        ),
      ],
    ),
  ],
);

PluginCatalog demoPluginCatalog(DemoManagementStore store) {
  final installed = store
      .items(ManagedKind.plugin)
      .where((item) => !item.failed);
  final pages = <PluginPageId, PluginPage>{};
  for (final item in installed) {
    final checklist = (plugin: item.name, name: 'checklist');
    pages[checklist] = PluginPage(checklist, '检查清单', item.name);
    if (item.name == '待办清单') {
      final guide = (plugin: item.name, name: 'guide');
      pages[guide] = PluginPage(guide, '使用说明', item.name);
    }
  }
  return (
    installed: installed.map((item) => item.name).toSet(),
    pages: pages,
    failures: {},
  );
}

void openDemoPluginPage(
  BuildContext context,
  DemoManagementStore store,
  PluginPageId page,
) {
  final item = store
      .items(ManagedKind.plugin)
      .where((item) => !item.failed && item.name == page.plugin)
      .firstOrNull;
  if (item == null) return;
  if (page.name == 'checklist') {
    unawaited(_openStandalone(context, store, item.id));
  } else {
    unawaited(
      openChatDocument(
        context,
        '使用说明',
        '# 待办清单\n\n在检查清单中添加样例条目，或从聊天卡片打开相关工作台。',
      ),
    );
  }
}

Future<void> _openChatPreview(BuildContext context, DemoChatStore chat) async {
  for (final session in chat.sessions) {
    final card = session.messages
        .where((message) => message.hasPlugin)
        .lastOrNull;
    if (card != null) {
      await openChatPlugin(context, chat, session.id, card.id);
      return;
    }
  }
  final session = chat.createSession(title: '插件卡片样例');
  chat.sendWorkbench(session.id, '把样例资料加入检查清单。');
  await openChatSession(context, chat, session.id);
}

Future<void> _openStandalone(
  BuildContext context,
  DemoManagementStore store,
  int id,
) => pushPreviewPage(
  context,
  title: '检查清单',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final entries = store.viewChecklist(id);
      final item = store.item(id);
      return PreviewPage(
        title: item?.name ?? '插件页面',
        sections: [
          PreviewSection(
            title: '检查清单',
            rows: [
              if (entries.isEmpty) const PreviewRow(label: '暂无清单条目'),
              for (final entry in entries)
                PreviewRow(label: entry, value: '已添加'),
              PreviewRow(
                label: '添加样例条目',
                onTap: item == null || entries.contains('确认工具结果已核对')
                    ? null
                    : () => store.addChecklistEntry(id, '确认工具结果已核对'),
              ),
            ],
          ),
        ],
      );
    },
  ),
);
