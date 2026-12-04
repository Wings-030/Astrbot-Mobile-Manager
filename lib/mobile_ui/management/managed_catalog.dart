// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_management.dart';
import '../overview/activity_metric.dart';
import 'knowledge_page.dart';
import 'managed_form.dart';
import 'plugin_pages.dart';

Future<void> openManagedCatalog(
  BuildContext context,
  DemoManagementStore store,
  ManagedKind kind,
) => pushPreviewPage(
  context,
  title: kind.title,
  builder: (_) => ManagedCatalogPage(store: store, kind: kind),
);

Future<void> openManagedDetail(
  BuildContext context,
  DemoManagementStore store,
  ManagedItem entry,
) => pushPreviewPage(
  context,
  title: entry.name,
  builder: (_) => ManagedDetailPage(store: store, id: entry.id),
);

String managedStatus(ManagedItem entry) =>
    switch ((entry.enabled, entry.failed, entry.kind)) {
      (_, true, ManagedKind.plugin) => '加载失败',
      (false, _, _) => '停用',
      (_, true, _) => '异常',
      (true, false, ManagedKind.platform) => '在线',
      (true, false, ManagedKind.provider) => '可用',
      _ => '启用',
    };

String? managedSummary(DemoManagementStore store, ManagedItem entry) =>
    switch (entry.kind) {
      ManagedKind.platform =>
        '${entry.field<String>('type')} · ${entry.field<String>('account')}',
      ManagedKind.provider =>
        '${entry.field<String>('type')} · ${entry.field<String>('model')}',
      ManagedKind.source ||
      ManagedKind.marketSource ||
      ManagedKind.mcp => entry.field<String>('endpoint'),
      ManagedKind.route || ManagedKind.rule => [
        entry.field<String>('session') ?? entry.field<String>('sender')!,
        store.item(entry.field<int>('profile') ?? 0)?.name ?? '使用默认配置',
      ].join(' · '),
      ManagedKind.group => (entry.values['sessions']! as List).join('、'),
      ManagedKind.persona =>
        store.item(entry.field<int>('folder') ?? 0)?.name ?? '未分组',
      ManagedKind.agent => entry.field<String>('runtime'),
      ManagedKind.knowledge ||
      ManagedKind.alkaidCollection => '${store.documents(entry.id).length} 份文档',
      ManagedKind.job => entry.field<String>('schedule'),
      ManagedKind.plugin =>
        'v1.${entry.version - 1} · ${entry.origin ?? '样例插件'}',
      ManagedKind.command => entry.field<String>('trigger'),
      ManagedKind.template => store.activeTemplate == entry.id ? '当前模板' : null,
      _ => entry.field<String>('description'),
    };

bool managedCanToggle(ManagedKind kind) => switch (kind) {
  ManagedKind.platform ||
  ManagedKind.provider ||
  ManagedKind.job ||
  ManagedKind.plugin ||
  ManagedKind.command ||
  ManagedKind.tool ||
  ManagedKind.mcp ||
  ManagedKind.skill => true,
  _ => false,
};

class ManagedCatalogPage extends StatelessWidget {
  const ManagedCatalogPage({
    super.key,
    required this.store,
    required this.kind,
  });

  final DemoManagementStore store;
  final ManagedKind kind;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final entries = store.items(kind).toList();
      return PreviewPage(
        title: kind.title,
        sections: [
          if (kind == ManagedKind.persona && entries.isNotEmpty) ...[
            for (final folder in [...store.items(ManagedKind.folder), null])
              if (entries.any((entry) => entry.values['folder'] == folder?.id))
                PreviewSection(
                  title: folder?.name ?? '未分组',
                  rows: [
                    for (final entry in entries)
                      if (entry.values['folder'] == folder?.id)
                        _row(context, entry),
                  ],
                ),
          ] else
            PreviewSection(
              rows: [
                if (entries.isEmpty) PreviewRow(label: '暂无${kind.item}'),
                for (final entry in entries) _row(context, entry),
              ],
            ),
          if (kind != ManagedKind.tool)
            PreviewSection(
              rows: [
                if (kind != ManagedKind.command)
                  PreviewRow(
                    label: '新建${kind.item}',
                    onTap: store.connected
                        ? () async {
                            final entry = await editManagedItem(
                              context,
                              store,
                              kind,
                            );
                            if (entry != null && context.mounted) {
                              await openManagedDetail(context, store, entry);
                            }
                          }
                        : null,
                  ),
                ..._related(context),
              ],
            ),
        ],
      );
    },
  );

  Widget _row(BuildContext context, ManagedItem entry) => PreviewRow(
    key: ValueKey(entry.id),
    label: entry.name,
    detail: managedSummary(store, entry),
    value: managedCanToggle(kind) ? managedStatus(entry) : null,
    onTap: () => openManagedDetail(context, store, entry),
  );

  Iterable<Widget> _related(BuildContext context) sync* {
    switch (kind) {
      case ManagedKind.persona:
        yield PreviewRow(
          label: '人格文件夹',
          onTap: () => openManagedCatalog(context, store, ManagedKind.folder),
        );
      case ManagedKind.route:
        yield PreviewRow(
          label: '会话规则',
          onTap: () => openManagedCatalog(context, store, ManagedKind.rule),
        );
        yield PreviewRow(
          label: '会话分组',
          onTap: () => openManagedCatalog(context, store, ManagedKind.group),
        );
      case ManagedKind.command:
        yield PreviewRow(
          label: '命令冲突',
          onTap: () => pushPreviewPage(
            context,
            title: '命令冲突',
            builder: (_) => _CommandConflicts(store),
          ),
        );
      case ManagedKind.mcp:
        yield PreviewRow(
          label: '同步 ModelScope',
          onTap: store.connected ? () => _sync(context) : null,
        );
      case ManagedKind.skill:
        yield PreviewRow(
          label: '批量导入样例包',
          onTap: store.connected
              ? () => showManagedResult(
                  context,
                  '导入结果',
                  '已新增 ${store.importSkills()} 个 Skill。',
                )
              : null,
        );
        yield PreviewRow(
          label: 'Neo Skills 候选与发布',
          onTap: () => pushPreviewPage(
            context,
            title: 'Neo Skills',
            builder: (_) => _NeoSkills(store),
          ),
        );
      case ManagedKind.template:
        yield PreviewRow(
          label: '恢复默认模板',
          onTap: store.connected
              ? () async {
                  if (await confirmManagedAction(
                        context,
                        '恢复默认模板？',
                        '将还原默认内容并设为当前模板。',
                        '恢复',
                      ) &&
                      context.mounted) {
                    store.selectTemplate(null);
                  }
                }
              : null,
        );
      default:
        break;
    }
  }

  Future<void> _sync(BuildContext context) async {
    store.syncMcp();
    await showManagedResult(context, '同步完成', '已更新 ModelScope 样例服务。');
  }
}

class ManagedDetailPage extends StatelessWidget {
  const ManagedDetailPage({super.key, required this.store, required this.id});

  final DemoManagementStore store;
  final int id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final entry = store.item(id);
      if (entry == null) {
        return const PreviewPage(
          title: '详情',
          sections: [
            PreviewSection(rows: [PreviewRow(label: '这条记录已移除')]),
          ],
        );
      }
      return PreviewPage(
        title: entry.name,
        sections: [
          if (managedCanToggle(entry.kind) ||
              !store.connected ||
              entry.failed ||
              entry.result != null)
            PreviewSection(
              rows: [
                if (managedCanToggle(entry.kind))
                  ManagedSwitch(
                    label: '启用',
                    value: entry.enabled,
                    onChanged:
                        store.connected &&
                            !(entry.kind == ManagedKind.plugin && entry.failed)
                        ? (enabled) => store.setEnabled(id, enabled)
                        : null,
                  ),
                if (!store.connected) const ManagedFeedback('连接中断，显示最后记录'),
                if (entry.failed)
                  PreviewRow(label: '状态', value: managedStatus(entry)),
                if (entry.result != null) ManagedFeedback(entry.result!),
              ],
            ),
          PreviewSection(
            title: '配置',
            rows: [
              ..._readFields(managedFields(entry.kind), entry.values),
              PreviewRow(
                label: switch (entry.kind) {
                  ManagedKind.skill => '编辑 SKILL.md',
                  ManagedKind.alkaidCollection => '编辑集合名称',
                  _ => '编辑配置',
                },
                onTap: store.connected
                    ? () => editManagedItem(
                        context,
                        store,
                        entry.kind,
                        item: entry,
                      )
                    : null,
              ),
            ],
          ),
          ...switch (entry.kind) {
            ManagedKind.knowledge || ManagedKind.alkaidCollection =>
              knowledgeSections(context, store, entry),
            ManagedKind.plugin => pluginSections(context, store, entry),
            _ => [
              if (_hasActions(entry.kind))
                PreviewSection(
                  title: '操作',
                  rows: _actions(context, entry).toList(),
                ),
            ],
          },
          if (entry.kind != ManagedKind.command &&
              entry.kind != ManagedKind.tool)
            PreviewSection(
              rows: [
                PreviewRow(
                  label: entry.kind == ManagedKind.plugin
                      ? '卸载插件'
                      : '删除${entry.kind.item}',
                  onTap: store.connected ? () => _remove(context, entry) : null,
                ),
              ],
            ),
        ],
      );
    },
  );

  Iterable<Widget> _readFields(
    List<ManagedField> fields,
    Map<String, Object?> values,
  ) sync* {
    for (final field in fields) {
      final value = values[field.key];
      if (field.key == 'name' || value == null || value == '') continue;
      if (field.type == ManagedFieldType.object) {
        yield* _readFields(field.fields, value as Map<String, Object?>);
        continue;
      }
      yield PreviewRow(
        label: field.label,
        detail: switch (value) {
          bool value => value ? '开启' : '关闭',
          List value => value.isEmpty ? '无' : value.join('、'),
          int value when field.reference != null =>
            store.item(value)?.name ?? '未选择',
          _ => value.toString(),
        },
      );
    }
  }

  bool _hasActions(ManagedKind kind) => switch (kind) {
    ManagedKind.platform ||
    ManagedKind.provider ||
    ManagedKind.source ||
    ManagedKind.profile ||
    ManagedKind.persona ||
    ManagedKind.agent ||
    ManagedKind.job ||
    ManagedKind.marketSource ||
    ManagedKind.mcp ||
    ManagedKind.skill ||
    ManagedKind.template => true,
    _ => false,
  };

  Iterable<Widget> _actions(BuildContext context, ManagedItem entry) sync* {
    switch (entry.kind) {
      case ManagedKind.platform:
        yield _check(context, '连接测试');
        yield PreviewRow(
          label: '注册与连接信息',
          onTap: () => _openRegistration(context),
        );
        yield PreviewRow(
          label: '发送测试消息',
          onTap: store.connected
              ? () => sendManagedTestMessage(context, store, entry)
              : null,
        );
      case ManagedKind.provider:
        yield _check(context, '测试提供商');
        if (entry.field<String>('type') == '向量') {
          yield PreviewRow(
            label: '检查嵌入维度',
            onTap: store.connected
                ? () => store.report(id, '样例嵌入维度为 768', call: true)
                : null,
          );
        }
      case ManagedKind.source:
        yield PreviewRow(
          label: '列出样例模型',
          onTap: () => _sourceModels(context, entry),
        );
        yield PreviewRow(
          label: '查看已添加的提供商',
          onTap: () => pushPreviewPage(
            context,
            title: '来源提供商',
            builder: (_) => ListenableBuilder(
              listenable: store,
              builder: (context, _) {
                final providers = store
                    .items(ManagedKind.provider)
                    .where((item) => item.values['source'] == id);
                return PreviewPage(
                  title: '来源提供商',
                  sections: [
                    PreviewSection(
                      rows: [
                        if (providers.isEmpty) const PreviewRow(label: '暂无提供商'),
                        for (final provider in providers)
                          PreviewRow(
                            label: provider.name,
                            onTap: () =>
                                openManagedDetail(context, store, provider),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        );
      case ManagedKind.profile:
        yield PreviewRow(
          label: '会话映射',
          onTap: () => openManagedCatalog(context, store, ManagedKind.route),
        );
      case ManagedKind.persona:
        yield PreviewRow(
          label: '向前移动',
          onTap: store.connected ? () => store.movePersona(id, -1) : null,
        );
        yield PreviewRow(
          label: '向后移动',
          onTap: store.connected ? () => store.movePersona(id, 1) : null,
        );
      case ManagedKind.agent:
        yield PreviewRow(
          label: '运行样例',
          onTap: store.connected
              ? () => store.report(
                  id,
                  '${entry.field<String>('runtime')} 已完成样例代理任务',
                  call: true,
                )
              : null,
        );
      case ManagedKind.job:
        final next = store.nextJob(entry);
        yield PreviewRow(
          label: '下次执行',
          detail: next == null
              ? (entry.enabled ? '没有匹配的时间' : '任务已停用')
              : '${activityTime(next, date: true)} ${activityTime(next, date: false)}',
        );
        yield PreviewRow(
          label: '立即运行',
          onTap: store.connected
              ? () => store.report(
                  id,
                  entry.enabled
                      ? '样例任务已执行 · ${entry.field<String>('recipient')}'
                      : '任务已停用，请启用后运行',
                  failed: !entry.enabled,
                  call: entry.enabled,
                )
              : null,
        );
      case ManagedKind.marketSource:
        yield PreviewRow(
          label: '设为当前市场源',
          value: store.marketSource == id ? '当前' : null,
          onTap: () => store.setMarketSource(id),
        );
        yield PreviewRow(
          label: '移到来源列表首位',
          onTap: store.connected ? () => store.reorderMarketSource(id) : null,
        );
      case ManagedKind.mcp:
        yield _check(context, '测试 MCP 服务');
      case ManagedKind.skill:
        yield PreviewRow(
          label: '查看 SKILL.md',
          onTap: () => openChatDocument(
            context,
            'SKILL.md',
            entry.field<String>('file')!,
          ),
        );
        yield PreviewRow(
          label: '导出样例包',
          onTap: () => openChatDocument(
            context,
            '导出预览',
            '${entry.name}/SKILL.md\n\n${entry.field<String>('file')}',
          ),
        );
      case ManagedKind.template:
        yield PreviewRow(
          label: '预览样例',
          onTap: () => openChatDocument(
            context,
            '模板预览',
            entry.field<String>('body')!.replaceAll('{{text}}', '周报已生成，周五复核。'),
          ),
        );
        yield PreviewRow(
          label: '设为当前模板',
          value: store.activeTemplate == id ? '当前' : null,
          onTap: store.connected ? () => store.selectTemplate(id) : null,
        );
      default:
        break;
    }
  }

  PreviewRow _check(BuildContext context, String label) => PreviewRow(
    label: label,
    onTap: store.connected
        ? () async {
            final result = await chatOptions(context, label, {
              true: '模拟连接成功',
              false: '模拟请求超时',
            });
            if (result != null && context.mounted) {
              store.runCheck(id, succeed: result);
            }
          }
        : null,
  );

  Future<void> _remove(BuildContext context, ManagedItem entry) async {
    final plugin = entry.kind == ManagedKind.plugin;
    final detail = switch (entry.kind) {
      ManagedKind.profile => '关联的会话映射和覆盖规则也会移除。',
      ManagedKind.knowledge => '库中的样例文档和导入任务也会移除。',
      ManagedKind.alkaidCollection => '集合中的样例文档和导入任务也会移除。',
      ManagedKind.folder => '该文件夹中的人格会移到未分组。',
      _ => '将移除「${entry.name}」及其样例配置。',
    };
    if (await confirmManagedAction(
          context,
          plugin ? '卸载插件？' : '删除${entry.kind.item}？',
          detail,
          plugin ? '卸载' : '删除',
        ) &&
        context.mounted) {
      store.remove(id);
      if (store.item(id) == null) Navigator.of(context).pop();
    }
  }

  Future<void> _openRegistration(BuildContext context) => pushPreviewPage(
    context,
    title: '注册与连接信息',
    builder: (_) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final entry = store.item(id);
        final callback =
            'https://astrbot.example.invalid/webhooks/platforms/demo-$id';
        return PreviewPage(
          title: '注册与连接信息',
          sections: [
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '样例授权',
                  detail: entry?.field<String>('account'),
                ),
                PreviewRow(label: 'Webhook', detail: callback),
                PreviewRow(
                  label: '授权状态',
                  value: store.isPlatformRegistered(id) ? '已验证' : '待验证',
                ),
                PreviewRow(
                  label: '已接收回调',
                  value: '${store.platformCallbacks(id)} 条',
                ),
                PreviewRow(
                  label: '复制回调地址',
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: callback));
                    if (context.mounted) {
                      await showManagedResult(context, '已复制', callback);
                    }
                  },
                ),
                PreviewRow(
                  label: '模拟授权验证',
                  onTap: store.connected
                      ? () => store.registerPlatform(id)
                      : null,
                ),
                PreviewRow(
                  label: '注入样例回调',
                  onTap: store.connected
                      ? () => store.receivePlatformCallback(id)
                      : null,
                ),
                if (entry?.result != null) ManagedFeedback(entry!.result!),
              ],
            ),
          ],
        );
      },
    ),
  );

  Future<void> _sourceModels(BuildContext context, ManagedItem entry) =>
      pushPreviewPage(
        context,
        title: '样例模型',
        builder: (context) => PreviewPage(
          title: '样例模型',
          sections: [
            PreviewSection(
              rows: [
                for (final (index, model) in demoModels.indexed)
                  PreviewRow(
                    label: model,
                    detail: providerTypes[index],
                    onTap: store.connected
                        ? () async {
                            final provider = await editManagedItem(
                              context,
                              store,
                              ManagedKind.provider,
                              defaults: {
                                'name': '${entry.name} · $model',
                                'source': id,
                                'model': model,
                                'type': providerTypes[index],
                              },
                            );
                            if (provider != null && context.mounted) {
                              await openManagedDetail(context, store, provider);
                            }
                          }
                        : null,
                  ),
              ],
            ),
          ],
        ),
      );
}

Future<void> sendManagedTestMessage(
  BuildContext context,
  DemoManagementStore store,
  ManagedItem platform,
) async {
  final recipient = await chatOptions(context, '选择接收方', {
    for (final name in demoRecipients) name: name,
  });
  if (recipient == null || !context.mounted) return;
  final entry = store.item(platform.id);
  if (entry == null || !store.connected) return;
  final offline = !entry.enabled || entry.failed;
  final result = offline ? '投递失败：平台离线' : '已向 $recipient 投递样例消息';
  store.report(entry.id, result, failed: offline, call: !offline);
  await showManagedResult(context, '投递结果', result);
}

Future<void> showManagedResult(
  BuildContext context,
  String title,
  String message,
) => showCupertinoDialog<void>(
  context: context,
  builder: (context) => CupertinoAlertDialog(
    title: Text(title),
    content: Text(message),
    actions: [
      CupertinoDialogAction(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('好'),
      ),
    ],
  ),
);

Future<bool> confirmManagedAction(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class _CommandConflicts extends StatelessWidget {
  const _CommandConflicts(this.store);
  final DemoManagementStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final commands = <String, List<ManagedItem>>{};
      for (final command
          in store.items(ManagedKind.command).where((item) => item.enabled)) {
        commands
            .putIfAbsent(
              command.field<String>('trigger')!.toLowerCase(),
              () => [],
            )
            .add(command);
      }
      final conflicts = commands.entries.where(
        (group) => group.value.length > 1,
      );
      return PreviewPage(
        title: '命令冲突',
        sections: [
          if (conflicts.isEmpty)
            const PreviewSection(rows: [PreviewRow(label: '没有命令冲突')]),
          for (final conflict in conflicts)
            PreviewSection(
              title: conflict.key,
              rows: [
                for (final command in conflict.value)
                  PreviewRow(
                    label: command.name,
                    onTap: () => openManagedDetail(context, store, command),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class _NeoSkills extends StatelessWidget {
  const _NeoSkills(this.store);
  final DemoManagementStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => PreviewPage(
      title: 'Neo Skills',
      sections: [
        PreviewSection(
          title: '候选',
          rows: [
            if (!store.neoCandidate) const PreviewRow(label: '暂无候选'),
            if (store.neoCandidate) ...[
              PreviewRow(
                label: '周报整理 v2',
                value: store.neoEvaluated ? '评估通过' : '待评估',
                onTap: () =>
                    openChatDocument(context, '候选内容', '# 周报整理 v2\n添加风险与负责人字段。'),
              ),
              PreviewRow(
                label: '评估候选',
                onTap: store.connected
                    ? () => store.neoAction('evaluate')
                    : null,
              ),
              PreviewRow(
                label: '发布候选',
                onTap: store.connected && store.neoEvaluated
                    ? () => store.neoAction('promote')
                    : null,
              ),
              PreviewRow(
                label: '移除候选',
                onTap: store.connected
                    ? () async {
                        if (await confirmManagedAction(
                              context,
                              '移除候选？',
                              '可从样例目录重新同步。',
                              '移除',
                            ) &&
                            context.mounted) {
                          store.neoAction('deleteCandidate');
                        }
                      }
                    : null,
              ),
            ],
            PreviewRow(
              label: '同步样例候选',
              onTap:
                  store.connected &&
                      !store.neoCandidate &&
                      !store.neoReleases.contains(2)
                  ? () => store.neoAction('sync')
                  : null,
            ),
          ],
        ),
        PreviewSection(
          title: '发布记录',
          rows: [
            for (final version in store.neoReleases)
              PreviewRow(
                label: '周报整理 v$version',
                value: store.neoActive == version ? '生效中' : '未使用',
                onTap: store.connected
                    ? () async {
                        final action = await chatOptions(context, '版本操作', {
                          'view': '查看版本内容',
                          if (store.neoActive != version) 'rollback': '设为当前版本',
                          if (store.neoActive != version)
                            'deleteRelease': '删除版本',
                        });
                        if (action == 'view' && context.mounted) {
                          await openChatDocument(
                            context,
                            '周报整理 v$version',
                            version == 1 ? '汇总进展和行动项。' : '汇总进展、风险、负责人和行动项。',
                          );
                        } else if (action == 'deleteRelease' &&
                            context.mounted) {
                          if (await confirmManagedAction(
                                context,
                                '删除版本？',
                                '此版本将从样例发布记录移除。',
                                '删除',
                              ) &&
                              context.mounted) {
                            store.neoAction(action!, version: version);
                          }
                        } else if (action != null && context.mounted) {
                          store.neoAction(action, version: version);
                        }
                      }
                    : null,
              ),
          ],
        ),
      ],
    ),
  );
}
