// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Canvas, Paint, Rect, Size;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:qr/qr.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/management/live_core_management_repository.dart';
import '../../data/management/profile_models.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../conversations/live_conversation_groups.dart' show pickLiveOrigin;
import 'live_admin_widgets.dart';
import 'profile_model_picker.dart';

enum CoreAdmin { bots, providers, profiles, routes, commands, tools, system }

Future<void> openCoreAdministration(
  BuildContext context,
  DashboardSession session,
  CoreAdmin area,
) async {
  if (session.verifiedChannel == null) {
    await dashboardMessage(context, AstrBotApiProblem.unavailable.message);
    return;
  }
  final repo = LiveCoreManagementRepository(session.scopedSdk());
  final pages = _CorePages(repo, session);
  switch (area) {
    case CoreAdmin.bots:
      await pages.bots(context);
    case CoreAdmin.providers:
      await pages.providers(context);
    case CoreAdmin.profiles:
      await pages.profiles(context);
    case CoreAdmin.routes:
      await pages.routes(context);
    case CoreAdmin.commands:
      try {
        await pages.commands(context);
      } on AstrBotApiException catch (error) {
        if (context.mounted)
          await dashboardMessage(context, error.problem.message);
      }
    case CoreAdmin.tools:
      await pages.tools(context);
    case CoreAdmin.system:
      await pages.system(context);
  }
}

String adminId(ConfigMap row, [String key = 'id']) =>
    managementText(row[key]) ??
    (throw const AstrBotApiException(AstrBotApiProblem.invalidResponse));

String adminTitle(ConfigMap row) =>
    managementText(row['display_name']) ??
    managementText(row['name']) ??
    managementText(row['title']) ??
    managementText(row['id']) ??
    '未命名';

String? _nullable(ConfigMap row, String field) => managementText(row[field]);

class _CorePages {
  const _CorePages(this.repo, this.session);
  final LiveCoreManagementRepository repo;
  final DashboardSession session;

  void _refreshOverview() =>
      unawaited(session.overviewRepository.refresh(force: true));

  Future<void> bots(BuildContext context) => pushPreviewPage(
    context,
    title: '消息平台',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '消息平台',
      load: repo.bots,
      name: adminTitle,
      detail: (row) => _nullable(row, 'type'),
      onChanged: _refreshOverview,
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新增平台实例',
          onTap: () => run(() => _addBot(context, reload)),
        ),
        PreviewRow(
          label: '平台运行状态',
          onTap: () => pushPreviewPage(
            context,
            title: '平台运行状态',
            builder: (_) => LiveAdminCatalog<ConfigMap>(
              title: '平台运行状态',
              load: repo.botStatus,
              name: adminTitle,
              detail: (row) => switch (row['status']) {
                'running' => '运行中',
                'stopped' => '已停止',
                'error' => '异常',
                'pending' => '待启动',
                _ => '未知',
              },
            ),
          ),
        ),
      ],
      open: _botActions,
    ),
  );

  Future<void> _addBot(BuildContext context, VoidCallback reload) async {
    final types = await repo.botTypes();
    if (!context.mounted) return;
    final type = await chatOptions(context, '选择平台类型', {
      for (final type in types) adminId(type, 'type'): adminTitle(type),
    });
    if (type == null || !context.mounted) return;
    final schema = types.firstWhere((row) => row['type'] == type);
    final id = await chatText(context, '平台实例 ID');
    if (id == null || !context.mounted) return;
    final values = {
      ...managementOptional(schema['default_config']),
      'id': id,
      'type': type,
    };
    if (const {
      'lark',
      'weixin_oc',
      'dingtalk',
      'qq_official',
      'qq_official_webhook',
    }.contains(type)) {
      final method = await chatOptions(context, '选择配置方式', {
        'form': '填写平台配置',
        'qr': '扫码注册',
      });
      if (method == null || !context.mounted) return;
      if (method == 'qr') {
        if (type == 'lark') {
          final domain = await chatOptions(context, '飞书服务区域', {
            'https://open.feishu.cn': '飞书',
            'https://open.larksuite.com': 'Lark',
          });
          if (domain == null || !context.mounted) return;
          values['domain'] = domain;
        }
        final result = await Navigator.of(context).push<ConfigMap>(
          CupertinoPageRoute(
            builder: (_) =>
                _BotRegistration(repo: repo, type: type, config: values),
          ),
        );
        if (result == null || !context.mounted) return;
        values.addAll(result);
      }
    }
    final saved = await editLiveConfiguration(
      context,
      '新建平台实例',
      (
        values: values,
        schema: {
          ...managementOptional(schema['schema']),
          'type': {'readonly': true},
        },
      ),
      (data) => repo.saveBot({...data, 'type': type}),
      onResultUnknown: reload,
    );
    if (saved) reload();
  }

  Future<void> _botActions(
    BuildContext context,
    ConfigMap row,
    VoidCallback changed,
  ) async {
    final id = adminId(row);
    var info = await repo.bot(id);
    if (!context.mounted) return;
    await openAdminActions(
      context,
      adminTitle(row),
      (context, run, redraw) => [
        PreviewRow(label: '实例 ID', detail: id),
        PreviewRow(
          label: info['enable'] == true ? '停用实例' : '启用实例',
          onTap: () => run(() async {
            await repo.toggleBot(id, info['enable'] != true);
            changed();
            info = await repo.bot(id);
            redraw();
          }),
        ),
        PreviewRow(
          label: '编辑平台配置',
          onTap: () => run(() async {
            final original = await repo.bot(id);
            final types = await repo.botTypes();
            final type = original['type'];
            final schema = <String, dynamic>{
              for (final item in types)
                if (item['type'] == type) ...managementOptional(item['schema']),
              'id': {'readonly': true},
              'type': {'readonly': true},
            };
            if (!context.mounted) return;
            if (await editLiveConfiguration(
              context,
              '编辑平台配置',
              (values: original, schema: schema),
              (next) async {
                requireSameConfig(original, await repo.bot(id));
                await repo.saveBot(next, id: id);
              },
              onResultUnknown: changed,
            )) {
              changed();
              info = await repo.bot(id);
              redraw();
            }
          }),
        ),
        PreviewRow(
          label: '查看实例状态',
          onTap: () => run(() async {
            final rows = await repo.botStatus();
            if (!context.mounted) return;
            final current = rows.where((row) => row['id'] == id).firstOrNull;
            if (current == null) {
              await dashboardMessage(context, '服务器暂无该实例的运行记录。');
            } else {
              await _result(
                context,
                '平台状态',
                Future.value(current),
                fields: const {
                  'status',
                  'type',
                  'error_count',
                  'message_count',
                },
              );
            }
          }),
        ),
        PreviewRow(
          label: '删除平台实例',
          onTap: () => run(() async {
            final cleanup = await Navigator.of(context).push<List<String>>(
              CupertinoPageRoute(builder: (_) => const _BotCleanup()),
            );
            if (cleanup == null || !context.mounted) return;
            final detail = cleanup.isEmpty ? id : '$id · 同时清理所选关联数据';
            if (await confirmChatDelete(context, '删除平台实例？', detail) &&
                context.mounted) {
              await repo.removeBot(
                id,
                cleanup: cleanup.isEmpty ? null : cleanup,
              );
              changed();
              if (context.mounted) Navigator.of(context).pop();
            }
          }),
        ),
      ],
      onResultUnknown: changed,
    );
  }

  Future<void> providers(
    BuildContext context, {
    String? source,
    VoidCallback? onChanged,
  }) => pushPreviewPage(
    context,
    title: source == null ? '模型提供商' : '模型源内的模型',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: source == null ? '模型提供商' : '模型源内的模型',
      load: () => repo.providers(source: source),
      name: adminTitle,
      detail: (row) => _nullable(row, 'model'),
      onChanged: onChanged ?? _refreshOverview,
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新增模型',
          onTap: () => run(() => _editModel(context, reload, source: source)),
        ),
        if (source == null)
          PreviewRow(
            label: '模型源',
            onTap: () => run(() => _modelSources(context, reload)),
          ),
      ],
      open: _providerActions,
    ),
  );

  Future<bool> _editModel(
    BuildContext context,
    VoidCallback reload, {
    String? source,
    String? id,
    String? model,
    bool sourceConfig = false,
    ValueChanged<String>? onRenamed,
  }) async {
    final catalog = await repo.providerCatalog();
    final templates = <String, ConfigMap>{};
    final names = <String, String>{};
    for (final entry in managementOptional(
      catalog['config_template'],
    ).entries) {
      final config = managementOptional(entry.value);
      if (managementText(config['type']) case final type?) {
        templates[type] = config;
        names.putIfAbsent(type, () => entry.key);
      }
    }
    final original = id == null
        ? null
        : sourceConfig
        ? await repo.modelSource(id)
        : await repo.provider(id);
    if (!context.mounted) return false;
    final sourceId = source ?? managementText(original?['provider_source_id']);
    String? type = managementText(original?['type']);
    if (type == null && sourceId != null) {
      type = managementText((await repo.modelSource(sourceId))['type']);
    }
    if (!context.mounted) return false;
    if (type == null) {
      type = await chatOptions(context, '选择提供商适配器', names);
    }
    if (type == null || !context.mounted) return false;
    final defaults = managementOptional(templates[type]);
    final metadata = managementOptional(
      catalog['items'] ?? catalog['metadata'],
    );
    final values =
        original ??
        (sourceId == null
            ? {...defaults, 'id': '', 'type': type}
            : {
                'id': model == null ? '' : '$sourceId/$model',
                'provider_source_id': sourceId,
                'model': model ?? '',
                'enable': true,
                'modalities': ['text', 'image', 'audio', 'tool_use'],
                'custom_extra_body': <String, dynamic>{},
              });
    String? savedId;
    final saved = await editLiveConfiguration(
      context,
      sourceConfig ? '模型源配置' : '模型配置',
      (
        values: values,
        schema: {
          if (sourceId == null) ...metadata,
          if (sourceId == null) 'type': {'readonly': true},
          if (sourceId != null) 'provider_source_id': {'readonly': true},
          if (sourceId != null) 'custom_extra_body': {'type': 'dict'},
          if (sourceId != null) 'max_context_tokens': {'type': 'int'},
        },
      ),
      (next) async {
        final nextId = managementText(next['id'])?.trim();
        if (nextId == null ||
            sourceId != null && managementText(next['model']) == null) {
          throw const AstrBotApiException(AstrBotApiProblem.rejected);
        }
        next['id'] = nextId;
        if (id != null) {
          requireSameConfig(
            original,
            sourceConfig ? await repo.modelSource(id) : await repo.provider(id),
          );
        }
        if (sourceConfig) {
          if (id == null &&
              (await repo.modelSources()).any((row) => row['id'] == nextId)) {
            throw const AstrBotApiException(AstrBotApiProblem.rejected);
          }
          await repo.saveModelSource(next, id: id);
        } else {
          await repo.saveProvider(next, id: id, source: source);
        }
        savedId = nextId;
      },
      onResultUnknown: reload,
    );
    if (!saved) return false;
    final renamed = savedId;
    if (id != null && renamed != null && renamed != id) {
      onRenamed?.call(renamed);
    }
    reload();
    return true;
  }

  Future<void> _providerActions(
    BuildContext context,
    ConfigMap row,
    VoidCallback changed,
  ) async {
    var id = adminId(row);
    var value = await repo.provider(id);
    if (!context.mounted) return;
    final type = row['provider_type'] ?? value['provider_type'];
    await openAdminActions(
      context,
      adminTitle(row),
      (context, run, redraw) => [
        PreviewRow(label: '模型 ID', detail: id),
        PreviewRow(
          label: '编辑模型',
          onTap: () => run(() async {
            final saved = await _editModel(
              context,
              changed,
              id: id,
              onRenamed: (next) => id = next,
            );
            if (!saved || !context.mounted) return;
            value = await repo.provider(id);
            redraw();
          }),
        ),
        PreviewRow(
          label: value['enable'] == true ? '停用模型' : '启用模型',
          onTap: () => run(() async {
            await repo.toggleProvider(id, value['enable'] != true);
            changed();
            value = await repo.provider(id);
            redraw();
          }),
        ),
        PreviewRow(
          label: '测试模型',
          onTap: () => run(
            () => _result(
              context,
              '模型测试',
              repo.probeProvider(id),
              fields: const {'id', 'model', 'type', 'status'},
            ),
          ),
        ),
        if (type == 'embedding' || type == 'embeddings')
          PreviewRow(
            label: '检测向量维度',
            onTap: () =>
                run(() => _result(context, '向量维度', repo.dimensions(id))),
          ),
        PreviewRow(
          label: '删除模型',
          onTap: () => run(() async {
            if (await confirmChatDelete(context, '删除该模型？', id) &&
                context.mounted) {
              await repo.removeProvider(id);
              changed();
              if (context.mounted) Navigator.of(context).pop();
            }
          }),
        ),
      ],
      onResultUnknown: changed,
    );
  }

  Future<void> _modelSources(
    BuildContext context,
    VoidCallback modelsChanged,
  ) => pushPreviewPage(
    context,
    title: '模型源',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '模型源',
      load: repo.modelSources,
      name: adminTitle,
      detail: (row) => _nullable(row, 'type'),
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新增模型源',
          onTap: () =>
              run(() => _editModel(context, reload, sourceConfig: true)),
        ),
      ],
      open: (context, row, changed) async {
        var id = adminId(row);
        void sourceChanged() {
          changed();
          modelsChanged();
        }

        await openAdminActions(
          context,
          adminTitle(row),
          (context, run, redraw) => [
            PreviewRow(
              label: '打开源内模型',
              onTap: () =>
                  providers(context, source: id, onChanged: modelsChanged),
            ),
            PreviewRow(
              label: '发现模型并添加',
              onTap: () => run(() async {
                final data = await repo.discoverModels(id);
                final models = data['models'];
                if (!context.mounted) return;
                if (models is! List || models.isEmpty) {
                  await dashboardMessage(context, '模型源没有返回可用模型。');
                  return;
                }
                final selected = await chatOptions(context, '选择模型', {
                  for (final name in models.whereType<String>()) name: name,
                });
                if (selected != null && context.mounted) {
                  await _editModel(
                    context,
                    modelsChanged,
                    source: id,
                    model: selected,
                  );
                }
              }),
            ),
            PreviewRow(
              label: '编辑模型源',
              onTap: () => run(
                () => _editModel(
                  context,
                  () {
                    sourceChanged();
                    redraw();
                  },
                  id: id,
                  sourceConfig: true,
                  onRenamed: (next) => id = next,
                ),
              ),
            ),
            PreviewRow(
              label: '删除模型源',
              onTap: () => run(() async {
                if (await confirmChatDelete(
                      context,
                      '删除模型源？',
                      '会同时删除 $id 下的模型。',
                    ) &&
                    context.mounted) {
                  await repo.removeModelSource(id);
                  sourceChanged();
                  if (context.mounted) Navigator.of(context).pop();
                }
              }),
            ),
          ],
          onResultUnknown: sourceChanged,
        );
      },
    ),
  );

  Future<void> profiles(BuildContext context) => pushPreviewPage(
    context,
    title: '配置档案',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '配置档案',
      load: repo.profiles,
      name: adminTitle,
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新建配置档案',
          onTap: () => run(() async {
            final name = await chatText(context, '配置档案名称');
            if (name == null || !context.mounted) return;
            final defaults = await repo.profileDefaults();
            if (!context.mounted) return;
            final saved = await editLiveConfiguration(
              context,
              '新建配置档案',
              defaults,
              (values) async {
                await repo.createProfile(name, values);
              },
              core: true,
              onResultUnknown: reload,
            );
            if (saved) reload();
          }),
        ),
      ],
      open: (context, row, changed) async {
        final id = adminId(row);
        var name = adminTitle(row);
        await openAdminActions(
          context,
          name,
          (context, run, redraw) => [
            PreviewRow(label: '名称', value: name),
            PreviewRow(
              label: '快捷模型切换',
              onTap: () => run(() async {
                if (await openProfileModelPicker(
                      context,
                      LiveProfileModelsRepository(repo),
                      (id: id, name: name),
                    ) !=
                    null) {
                  changed();
                }
              }),
            ),
            PreviewRow(
              label: '编辑配置',
              onTap: () =>
                  run(() => _editSettings(context, id: id, changed: changed)),
            ),
            if (id != 'default')
              PreviewRow(
                label: '重命名',
                onTap: () => run(() async {
                  final next = await chatText(
                    context,
                    '重命名配置档案',
                    initial: name,
                  );
                  if (next == null || !context.mounted) return;
                  await repo.renameProfile(id, next);
                  changed();
                  name = next;
                  redraw();
                }),
              ),
            if (id != 'default')
              PreviewRow(
                label: '删除配置档案',
                onTap: () => run(() async {
                  if (await confirmChatDelete(context, '删除配置档案？', name) &&
                      context.mounted) {
                    await repo.removeProfile(id);
                    changed();
                    if (context.mounted) Navigator.of(context).pop();
                  }
                }),
              ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  Future<void> system(BuildContext context) => openAdminActions(
    context,
    '系统设置',
    (context, run, _) => [
      PreviewRow(
        label: '编辑系统配置',
        onTap: () => run(() => _editSettings(context)),
      ),
      PreviewRow(
        label: '查看已注册适配器',
        onTap: () => run(() async {
          final counts = await repo.adapterCounts();
          if (context.mounted) {
            await dashboardMessage(
              context,
              '消息平台 ${counts.bots} 种，模型提供商 ${counts.providers} 种。',
            );
          }
        }),
      ),
      PreviewRow(label: '配置档案', onTap: () => profiles(context)),
      PreviewRow(label: '会话路由', onTap: () => routes(context)),
    ],
  );

  Future<void> _editSettings(
    BuildContext context, {
    String? id,
    VoidCallback? changed,
  }) async {
    Future<ConfigEditorData> read() =>
        id == null ? repo.system() : repo.profile(id);
    final config = await read();
    if (!context.mounted) return;
    final saved = await editLiveConfiguration(
      context,
      id == null ? '系统配置' : '配置档案',
      config,
      (next) async {
        requireSameConfig(config.values, (await read()).values);
        await repo.writeConfig(next, id: id);
      },
      core: true,
      onResultUnknown: changed,
    );
    if (saved) changed?.call();
  }

  Future<Map<String, String>> _profileNames() async => {
    for (final row in await repo.profiles()) adminId(row): adminTitle(row),
  };

  Future<void> routes(BuildContext context) => pushPreviewPage(
    context,
    title: '会话路由',
    builder: (_) => LiveAdminCatalog<MapEntry<String, String>>(
      title: '会话路由',
      load: () async => (await repo.routes()).entries.toList(),
      name: (row) => row.key,
      detail: (row) => row.value,
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新增会话映射',
          onTap: () => run(() async {
            final method = await chatOptions(context, '选择会话来源', {
              'list': '选取已知会话',
              'text': '输入会话标识',
            });
            if (method == null || !context.mounted) return;
            final origin = method == 'list'
                ? await pickLiveOrigin(context, session.chatRecords)
                : await chatText(context, '会话标识（UMO）');
            if (origin == null || !context.mounted) return;
            await _changeRoute(context, origin, reload);
          }),
        ),
        PreviewRow(
          label: '批量编辑映射',
          onTap: () => run(() async {
            final original = await repo.routes();
            if (!context.mounted) return;
            final updated = await adminInput<Map<String, String>>(
              context,
              '会话映射 JSON',
              initial: const JsonEncoder.withIndent('  ').convert(original),
              multiline: true,
              parse: (input) {
                final parsed = jsonDecode(input);
                if (parsed is! Map ||
                    parsed.values.any(
                      (value) => value is! String || value.isEmpty,
                    )) {
                  throw const FormatException();
                }
                return parsed.cast<String, String>();
              },
            );
            if (updated == null || !context.mounted) return;
            if (!await confirmChatDelete(
                  context,
                  '替换全部会话映射？',
                  '将保存 ${updated.length} 条映射。',
                  confirmLabel: '替换',
                ) ||
                !context.mounted)
              return;
            requireSameConfig(original, await repo.routes());
            await repo.writeRoutes(updated);
            reload();
          }),
        ),
      ],
      open: (context, row, changed) async {
        final action = await chatOptions(context, row.key, {
          'edit': '修改配置档案',
          'delete': '清除映射',
        });
        if (!context.mounted) return;
        if (action == 'edit') {
          await _changeRoute(context, row.key, changed);
        } else if (action == 'delete' &&
            await confirmChatDelete(
              context,
              '清除会话映射？',
              row.key,
              confirmLabel: '清除',
            )) {
          await repo.removeRoute(row.key);
          changed();
        }
      },
    ),
  );

  Future<void> _changeRoute(
    BuildContext context,
    String origin,
    VoidCallback changed,
  ) async {
    final choices = await _profileNames();
    if (!context.mounted) return;
    final selected = await chatOptions(context, '选择配置档案', choices);
    if (selected != null && context.mounted) {
      await repo.putRoute(origin, selected);
      changed();
    }
  }

  Future<void> commands(BuildContext context, {String? profile}) async {
    final data = await repo.commands(profile: profile);
    if (!context.mounted) return;
    await pushPreviewPage(
      context,
      title: '命令',
      builder: (_) => LiveAdminCatalog<ConfigMap>(
        title: '命令',
        load: () async =>
            _commands((await repo.commands(profile: profile))['items'])
                .toList(),
        name: (row) =>
            _nullable(row, 'effective_command') ??
            _nullable(row, 'handler_name') ??
            adminTitle(row),
        detail: (row) => _nullable(row, 'description'),
        controls: (context, run, _) => [
          if (data['wake_prefix'] is List)
            PreviewRow(
              label: '命令前缀',
              detail: (data['wake_prefix'] as List).whereType<String>().join(
                '、',
              ),
            ),
          PreviewRow(
            label: '选择前缀配置档案',
            onTap: () => run(() async {
              final choices = await _profileNames();
              if (!context.mounted) return;
              final selected = await chatOptions(context, '查看配置档案', choices);
              if (selected != null && context.mounted)
                await commands(context, profile: selected);
            }),
          ),
          PreviewRow(
            label: '冲突列表',
            onTap: () =>
                run(() => _result(context, '命令冲突', repo.commandConflicts())),
          ),
        ],
        open: (context, row, changed) async {
          final id = adminId(row, 'handler_full_name');
          var enabled = row['enabled'] == true;
          var currentPermission = managementText(row['permission']) ?? 'member';
          final title = _nullable(row, 'effective_command') ?? id;
          var alias = managementText(row['current_fragment']) ?? title;
          var aliases = row['aliases'] is List
              ? (row['aliases'] as List).whereType<String>().toList()
              : <String>[];
          await openAdminActions(
            context,
            title,
            (context, run, redraw) => [
              PreviewRow(
                label: enabled ? '停用命令' : '启用命令',
                onTap: () => run(() async {
                  await repo.changeCommand(id, enabled: !enabled);
                  changed();
                  enabled = !enabled;
                  redraw();
                }),
              ),
              PreviewRow(
                label: '命令名称及别名',
                detail: aliases.join('、'),
                onTap: () => run(() async {
                  final name = await chatText(context, '命令名称', initial: alias);
                  if (name == null || !context.mounted) return;
                  final text = await adminInput<String>(
                    context,
                    '别名（每行一项）',
                    initial: aliases.join('\n'),
                    multiline: true,
                  );
                  if (text == null || !context.mounted) return;
                  final updated = text
                      .split('\n')
                      .map((entry) => entry.trim())
                      .where((entry) => entry.isNotEmpty)
                      .toSet()
                      .toList();
                  await repo.changeCommand(id, alias: name, aliases: updated);
                  changed();
                  alias = name;
                  aliases = updated;
                  redraw();
                }),
              ),
              PreviewRow(
                label: '执行权限',
                value: currentPermission == 'admin' ? '管理员' : '成员',
                onTap: () => run(() async {
                  final permission = await chatOptions(context, '执行权限', {
                    'member': '成员',
                    'admin': '管理员',
                  });
                  if (permission == null || !context.mounted) return;
                  await repo.changeCommand(id, permission: permission);
                  changed();
                  currentPermission = permission;
                  redraw();
                }),
              ),
            ],
            onResultUnknown: changed,
          );
        },
      ),
    );
  }

  Iterable<ConfigMap> _commands(Object? items) sync* {
    for (final item in managementRows(items)) {
      yield item;
      if (item['sub_commands'] case final List children)
        yield* _commands(children);
    }
  }

  Future<void> tools(BuildContext context) => pushPreviewPage(
    context,
    title: '工具',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '工具',
      load: repo.tools,
      name: adminTitle,
      detail: (row) =>
          row['registered'] == false ? '已保存的设置' : _nullable(row, 'description'),
      open: (context, row, changed) async {
        final id = adminId(row, 'name');
        final key =
            _nullable(row, 'resource_key') ??
            _nullable(managementOptional(row['resource']), 'key');
        if (row['registered'] == false) {
          if (await confirmChatDelete(context, '清理已保存的工具设置？', id) &&
              context.mounted) {
            await repo.clearSavedTool(id, key);
            changed();
          }
          return;
        }
        var active = row['active'] == true;
        var permission = _nullable(row, 'permission') ?? 'member';
        await openAdminActions(
          context,
          id,
          (context, run, redraw) => [
            if (_nullable(row, 'description') case final detail?)
              PreviewRow(label: '说明', detail: detail),
            PreviewRow(
              label: active ? '停用工具' : '启用工具',
              onTap: () => run(() async {
                await repo.toggleTool(id, key, !active);
                changed();
                active = !active;
                redraw();
              }),
            ),
            PreviewRow(
              label: '执行权限',
              value: permission == 'admin' ? '管理员' : '成员',
              onTap: () => run(() async {
                final next = await chatOptions(context, '工具权限', {
                  'member': '成员',
                  'admin': '管理员',
                });
                if (next == null || !context.mounted) return;
                await repo.permitTool(id, key, next);
                changed();
                permission = next;
                redraw();
              }),
            ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );
}

Future<void> _result(
  BuildContext context,
  String title,
  Future<Object?> read, {
  Set<String>? fields,
}) async {
  final data = await read;
  if (!context.mounted) return;
  final visible = fields == null
      ? data
      : {
          if (data is Map)
            for (final row in data.entries)
              if (fields.contains(row.key) &&
                  (row.value is String ||
                      row.value is bool ||
                      row.value is num))
                '${row.key}': row.value,
        };
  if (visible == null || visible is Map && visible.isEmpty) {
    await dashboardMessage(context, '服务器已处理请求。');
  } else {
    await openChatDocument(
      context,
      title,
      const JsonEncoder.withIndent('  ').convert(visible),
    );
  }
}

class _BotRegistration extends StatefulWidget {
  const _BotRegistration({
    required this.repo,
    required this.type,
    required this.config,
  });
  final LiveCoreManagementRepository repo;
  final String type;
  final ConfigMap config;

  @override
  State<_BotRegistration> createState() => _BotRegistrationState();
}

class _BotRegistrationState extends State<_BotRegistration> {
  ConfigMap _result = {};
  Timer? _poll;
  bool _busy = false;

  bool get _pending =>
      const {'pending', 'slow_down'}.contains(_result['status']) &&
      managementText(_result['registration_code']) != null;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _submit({required bool poll}) async {
    if (_busy) return;
    _poll?.cancel();
    setState(() => _busy = true);
    try {
      final data = await widget.repo.registerBot(
        widget.type,
        poll ? 'poll' : 'start',
        widget.config,
        registrationCode: poll
            ? managementText(_result['registration_code'])
            : null,
        taskId: poll ? managementText(_result['task_id']) : null,
        bindKey: poll ? managementText(_result['bind_key']) : null,
      );
      if (!mounted) return;
      setState(() {
        if (!poll) _result = {};
        final interval = data['interval'] ?? _result['interval'];
        final seconds = interval is num ? interval.toInt() : 5;
        _result = {
          ..._result,
          ...data,
          'status': data['status'] ?? (poll ? 'error' : 'pending'),
          'interval': data['status'] == 'slow_down' ? seconds + 5 : seconds,
        };
      });
      if (_pending) _schedulePoll();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _schedulePoll() {
    final seconds = (_result['interval'] as int).clamp(1, 120).toInt();
    _poll = Timer(Duration(seconds: seconds), () {
      if (!mounted || !_pending) return;
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_submit(poll: true));
      } else {
        _schedulePoll();
      }
    });
  }

  Widget? _qr(String? value) {
    if (value == null) return null;
    if (value.startsWith('data:image/') &&
        value.contains(';base64,') &&
        value.length < 2 * 1024 * 1024) {
      try {
        return Image.memory(
          base64Decode(value.substring(value.indexOf(',') + 1)),
          height: 220,
          errorBuilder: (_, _, _) => const Text('无法显示二维码图片。'),
        );
      } on FormatException {
        return const Text('无法显示二维码图片。');
      }
    }
    try {
      final image = QrImage(QrCode(payload: QrPayload.fromString(value)));
      return Center(
        child: Semantics(
          label: '平台注册二维码',
          image: true,
          child: CustomPaint(
            size: const Size.square(220),
            painter: _RegistrationQr(image),
          ),
        ),
      );
    } on InputTooLongException {
      return const PreviewRow(label: '服务器返回的注册信息过长');
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _nullable(_result, 'status');
    final qr = _pending
        ? _qr(
            _nullable(_result, 'verification_uri_complete') ??
                _nullable(_result, 'qrcode_img_content') ??
                _nullable(_result, 'qrcode'),
          )
        : null;
    return PreviewPage(
      title: '平台注册',
      sections: [
        PreviewSection(
          rows: [
            if (status != null)
              PreviewRow(
                label: '状态',
                detail: switch (status) {
                  'created' => '授权成功',
                  'pending' || 'slow_down' => '等待扫码授权',
                  'denied' => '授权被拒绝',
                  'expired' => '二维码已过期',
                  _ => '授权失败',
                },
              ),
            if (qr != null) qr,
            if (status == 'created')
              PreviewRow(
                label: '继续填写并保存实例',
                onTap: () => Navigator.of(context).pop({
                  for (final field in const {
                    'app_id',
                    'app_secret',
                    'appid',
                    'secret',
                    'domain',
                    'weixin_oc_token',
                    'weixin_oc_account_id',
                    'weixin_oc_base_url',
                    'client_id',
                    'client_secret',
                  })
                    if (managementText(_result[field]) case final value?)
                      field: value,
                }),
              )
            else
              PreviewRow(
                label: _pending
                    ? '查询注册状态'
                    : status == null
                    ? '开始注册'
                    : '重新生成二维码',
                onTap: _busy ? null : () => _submit(poll: _pending),
              ),
          ],
        ),
        if (_busy) const Center(child: CupertinoActivityIndicator()),
      ],
    );
  }
}

class _RegistrationQr extends CustomPainter {
  const _RegistrationQr(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = CupertinoColors.white;
    canvas.drawRect(Offset.zero & size, paint);
    paint.color = CupertinoColors.black;
    paint.isAntiAlias = false;
    final step = size.width / (image.moduleCount + 8);
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH((col + 4) * step, (row + 4) * step, step, step),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_RegistrationQr oldDelegate) => oldDelegate.image != image;
}

class _BotCleanup extends StatefulWidget {
  const _BotCleanup();

  @override
  State<_BotCleanup> createState() => _BotCleanupState();
}

class _BotCleanupState extends State<_BotCleanup> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '选择关联数据',
    trailing: CupertinoButton(
      onPressed: () => Navigator.of(context).pop(_selected.toList()),
      padding: EdgeInsets.zero,
      child: const Text('继续'),
    ),
    sections: [
      PreviewSection(
        rows: [
          for (final item in const {
            'custom_rules': '会话覆盖规则',
            'preferences': '会话偏好',
            'routing': '会话路由',
            'cron_jobs': '计划任务',
            'conversations': '会话',
            'message_history': '消息历史',
            'traces': 'Trace 记录',
            'stats': '统计数据',
          }.entries)
            PreviewRow(
              label: item.value,
              selected: _selected.contains(item.key),
              onTap: () => setState(() {
                if (!_selected.add(item.key)) _selected.remove(item.key);
              }),
            ),
        ],
      ),
    ],
  );
}
