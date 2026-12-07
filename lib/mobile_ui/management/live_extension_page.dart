// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/management/live_core_management_repository.dart';
import '../../data/management/live_extension_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../conversations/live_conversation_groups.dart' show pickLiveOrigin;
import 'live_admin_widgets.dart';
import 'live_core_management_page.dart' show adminId, adminTitle;

enum ExtensionAdmin { personas, agents, jobs, mcp, templates }

Future<void> openLiveExtensions(
  BuildContext context,
  DashboardSession session,
  ExtensionAdmin area,
) async {
  if (session.verifiedChannel == null) {
    await dashboardMessage(context, AstrBotApiProblem.unavailable.message);
    return;
  }
  final pages = _ExtensionPages(
    LiveExtensionRepository(session.scopedSdk()),
    session,
  );
  await switch (area) {
    ExtensionAdmin.personas => pages.personas(context),
    ExtensionAdmin.agents => pages.agents(context),
    ExtensionAdmin.jobs => pages.jobs(context),
    ExtensionAdmin.mcp => pages.mcp(context),
    ExtensionAdmin.templates => pages.templates(context),
  };
}

class _ExtensionPages {
  const _ExtensionPages(this.repo, this.session);
  final LiveExtensionRepository repo;
  final DashboardSession session;

  Future<void> personas(
    BuildContext context, {
    String folder = '',
    String title = '人格',
    ValueChanged<String>? onMovedInto,
  }) {
    Future<List<ConfigMap>> siblings() async {
      final results = await Future.wait([
        repo.folders(folder),
        repo.personas(folder: folder),
      ]);
      return [...results.first, ...results.last]..sort(
        (a, b) => ((a['sort_order'] as num?) ?? 0).compareTo(
          (b['sort_order'] as num?) ?? 0,
        ),
      );
    }

    return pushPreviewPage(
      context,
      title: title,
      builder: (_) => LiveAdminCatalog<ConfigMap>(
        title: title,
        load: siblings,
        name: _personaTitle,
        detail: (row) => row.containsKey('persona_id') ? '人格' : '文件夹',
        controls: (context, run, reload) => [
          PreviewRow(
            label: '新建人格',
            onTap: () =>
                run(() => _editPersona(context, reload, folder: folder)),
          ),
          PreviewRow(
            label: '新建文件夹',
            onTap: () =>
                run(() => _editFolder(context, reload, folder: folder)),
          ),
          PreviewRow(
            label: '调整当前目录顺序',
            onTap: () => run(() => _reorder(context, siblings, reload)),
          ),
        ],
        open: (context, row, changed) async {
          final isPersona = row.containsKey('persona_id');
          final id = adminId(row, isPersona ? 'persona_id' : 'folder_id');
          final name = _personaTitle(row);
          await openAdminActions(
            context,
            name,
            (context, run, _) => [
              if (!isPersona)
                PreviewRow(
                  label: '打开文件夹',
                  onTap: () => personas(
                    context,
                    folder: id,
                    title: name,
                    onMovedInto: (target) {
                      if (target == folder) changed();
                      onMovedInto?.call(target);
                    },
                  ),
                ),
              PreviewRow(
                label: isPersona ? '编辑人格' : '修改名称与说明',
                onTap: () => run(
                  () => isPersona
                      ? _editPersona(context, changed, id: id)
                      : _editFolder(context, changed, folder: folder, row: row),
                ),
              ),
              PreviewRow(
                label: '移动到文件夹',
                onTap: () => run(() async {
                  final folders = await repo.personaTree();
                  if (!context.mounted) return;
                  final target = await chatOptions(context, '选择目标目录', {
                    '': '根目录',
                    ..._folderChoices(folders, excluded: isPersona ? null : id),
                  });
                  if (target == null || target == folder || !context.mounted)
                    return;
                  if (isPersona) {
                    await repo.movePersona(id, target.isEmpty ? null : target);
                  } else {
                    await repo.saveFolder({
                      'parent_id': target.isEmpty ? null : target,
                    }, id: id);
                  }
                  changed();
                  onMovedInto?.call(target);
                  if (context.mounted) Navigator.of(context).pop();
                }),
              ),
              PreviewRow(
                label: '删除',
                onTap: () => run(
                  () => _remove(
                    context,
                    isPersona ? '删除人格？' : '删除文件夹？',
                    name,
                    changed,
                    () async {
                      if (isPersona) {
                        await repo.removePersona(id);
                      } else {
                        final children = await repo.folders(id);
                        final personas = await repo.personas(folder: id);
                        if (children.isNotEmpty || personas.isNotEmpty) {
                          if (context.mounted)
                            await dashboardMessage(
                              context,
                              '请先移出文件夹中的人格和子文件夹。',
                            );
                          return false;
                        }
                        await repo.deleteFolder(id);
                      }
                      return true;
                    },
                  ),
                ),
              ),
            ],
            onResultUnknown: changed,
          );
        },
      ),
    );
  }

  static String _personaTitle(ConfigMap row) =>
      managementText(row['persona_id']) ?? adminTitle(row);

  Map<String, String> _folderChoices(
    List<ConfigMap> rows, {
    String? excluded,
    String prefix = '',
  }) => {
    for (final row in rows)
      if (row['folder_id'] != excluded) ...{
        adminId(row, 'folder_id'): '$prefix${adminTitle(row)}',
        if (row['children'] case final List children)
          ..._folderChoices(
            managementRows(children),
            excluded: excluded,
            prefix: '$prefix${adminTitle(row)} / ',
          ),
      },
  };

  Future<void> _reorder(
    BuildContext context,
    Future<List<ConfigMap>> Function() load,
    VoidCallback reload,
  ) async {
    final rows = await load();
    if (!context.mounted || rows.length < 2) return;
    final index = await chatOptions(context, '选择要移动的项目', {
      for (final (index, row) in rows.indexed) index: _personaTitle(row),
    });
    if (index == null || !context.mounted) return;
    final position = await chatOptions(context, '移动位置', {
      if (index > 0) -1: '上移一项',
      if (index + 1 < rows.length) 1: '下移一项',
    });
    if (position == null || !context.mounted) return;
    requireSameConfig(rows, await load());
    rows.insert(index + position, rows.removeAt(index));
    await repo.reorderPersonas(rows);
    reload();
  }

  Future<void> _editPersona(
    BuildContext context,
    VoidCallback changed, {
    String folder = '',
    String? id,
  }) async {
    final original = id == null
        ? const <String, dynamic>{}
        : await repo.persona(id);
    if (!context.mounted) return;
    await editLiveConfiguration(
      context,
      id == null ? '新建人格' : '编辑人格',
      (
        values: {
          'persona_id': id ?? '',
          'system_prompt': original['system_prompt'] ?? '',
          'begin_dialogs': original['begin_dialogs'] ?? <String>[],
          if (original.containsKey('tools')) 'tools': original['tools'],
          if (original.containsKey('skills')) 'skills': original['skills'],
          'custom_error_message': original['custom_error_message'] ?? '',
        },
        schema: {
          'persona_id': {'description': '人格 ID', 'readonly': id != null},
          'system_prompt': {'description': '系统提示词', 'type': 'text'},
          'begin_dialogs': {'description': '预设对话', 'type': 'list'},
          'tools': {'description': '工具授权', 'type': 'list'},
          'skills': {'description': '技能授权', 'type': 'list'},
          'custom_error_message': {'description': '出错时的回复'},
        },
      ),
      (values) async {
        final dialogues = values['begin_dialogs'];
        if (managementText(values['persona_id']) == null ||
            managementText(values['system_prompt']) == null ||
            dialogues is! List ||
            dialogues.length.isOdd ||
            dialogues.any((value) => value is! String)) {
          throw const AstrBotApiException(AstrBotApiProblem.rejected);
        }
        if (id != null) requireSameConfig(original, await repo.persona(id));
        if (id == null && folder.isNotEmpty) values['folder_id'] = folder;
        await repo.savePersona(values, create: id == null);
        changed();
      },
      onResultUnknown: changed,
    );
  }

  Future<void> _editFolder(
    BuildContext context,
    VoidCallback changed, {
    required String folder,
    ConfigMap? row,
  }) async {
    final name = await chatText(
      context,
      '文件夹名称',
      initial: managementText(row?['name']) ?? '',
    );
    if (name == null || !context.mounted) return;
    final description = await adminInput<String>(
      context,
      '说明',
      initial: managementText(row?['description']) ?? '',
    );
    if (description == null || !context.mounted) return;
    await repo.saveFolder({
      'name': name,
      'description': description,
      if (row == null && folder.isNotEmpty) 'parent_id': folder,
    }, id: row == null ? null : adminId(row, 'folder_id'));
    changed();
  }

  Future<void> agents(BuildContext context) => pushPreviewPage(
    context,
    title: '子代理',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '子代理',
      load: repo.agents,
      name: adminTitle,
      detail: (row) => managementText(row['runtime']),
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新建子代理',
          onTap: () => run(() => _editAgent(context, reload)),
        ),
        PreviewRow(
          label: '可用运行时',
          onTap: () => pushPreviewPage(
            context,
            title: '可用运行时',
            builder: (_) => LiveAdminCatalog<ConfigMap>(
              title: '可用运行时',
              load: repo.runtimes,
              name: (row) => adminId(row, 'runtime'),
            ),
          ),
        ),
      ],
      open: (context, row, changed) async {
        final id = adminId(row, 'config_id');
        await openAdminActions(
          context,
          adminTitle(row),
          (context, run, _) => [
            PreviewRow(
              label: '编辑子代理',
              onTap: () => run(() => _editAgent(context, changed, id: id)),
            ),
            PreviewRow(
              label: '删除子代理',
              onTap: () => run(
                () => _remove(
                  context,
                  '删除子代理？',
                  adminTitle(row),
                  changed,
                  () async {
                    await repo.deleteAgent(id);
                    return true;
                  },
                ),
              ),
            ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  Future<void> _editAgent(
    BuildContext context,
    VoidCallback changed, {
    String? id,
  }) async {
    final initial = id == null ? null : await repo.agent(id);
    if (!context.mounted) return;
    ConfigMap fields;
    if (initial != null) {
      fields = {
        for (final name in [
          'name',
          'description',
          'runtime',
          'enabled',
          'config',
        ])
          name: initial[name],
      };
    } else {
      final runtimes = await repo.runtimes();
      if (!context.mounted) return;
      final runtime = await chatOptions(context, '选择运行时', {
        for (final row in runtimes)
          adminId(row, 'runtime'): adminId(row, 'runtime'),
      });
      if (runtime == null || !context.mounted) return;
      fields = {
        'runtime': runtime,
        'name': '',
        'description': '',
        'enabled': true,
        'config': runtimes.firstWhere(
          (row) => row['runtime'] == runtime,
        )['config'],
      };
    }
    await editLiveConfiguration(
      context,
      '子代理配置',
      (
        values: fields,
        schema: const {
          'name': {'description': '名称'},
          'description': {'description': '说明'},
          'runtime': {'description': '运行时', 'readonly': true},
          'enabled': {'description': '启用'},
          'config': {'description': '运行时参数', 'type': 'object'},
        },
      ),
      (values) async {
        if (managementText(values['name']) == null)
          throw const AstrBotApiException(AstrBotApiProblem.rejected);
        if (id != null) requireSameConfig(initial, await repo.agent(id));
        await repo.saveAgent(values, id: id);
        changed();
      },
      onResultUnknown: changed,
    );
  }

  Future<void> jobs(BuildContext context) => pushPreviewPage(
    context,
    title: '计划任务',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '计划任务',
      load: repo.jobs,
      name: adminTitle,
      detail: (row) =>
          managementText(row['next_run_time']) ??
          managementText(row['cron_expression']),
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新建会话任务',
          onTap: () => run(() async {
            final source = await chatOptions(context, '目标会话', {
              'list': '选取会话',
              'text': '输入会话标识',
            });
            if (source == null || !context.mounted) return;
            final origin = source == 'list'
                ? await pickLiveOrigin(context, session.chatRecords)
                : await chatText(context, '会话标识（UMO）');
            if (origin == null || !context.mounted) return;
            await _editJob(context, reload, origin: origin);
          }),
        ),
      ],
      open: (context, row, changed) async {
        final id = adminId(row, 'job_id');
        var enabled = row['enabled'] == true;
        await openAdminActions(
          context,
          adminTitle(row),
          (context, run, redraw) => [
            PreviewRow(
              label: enabled ? '停用任务' : '启用任务',
              onTap: () => run(() async {
                await repo.toggleJob(id, !enabled);
                changed();
                enabled = !enabled;
                redraw();
              }),
            ),
            PreviewRow(
              label: '编辑任务',
              onTap: () => run(() async {
                final latest = (await repo.jobs())
                    .where((job) => job['job_id'] == id)
                    .firstOrNull;
                if (latest != null && context.mounted)
                  await _editJob(context, changed, row: latest);
              }),
            ),
            PreviewRow(
              label: '立即执行',
              onTap: () => run(() async {
                if (!await confirmChatDelete(
                      context,
                      '现在执行此任务？',
                      adminTitle(row),
                      confirmLabel: '执行',
                    ) ||
                    !context.mounted)
                  return;
                await repo.runJob(id);
                changed();
                if (context.mounted)
                  await dashboardMessage(context, '已提交执行请求。');
              }),
            ),
            PreviewRow(
              label: '删除任务',
              onTap: () => run(
                () => _remove(
                  context,
                  '删除计划任务？',
                  adminTitle(row),
                  changed,
                  () async {
                    await repo.deleteJob(id);
                    return true;
                  },
                ),
              ),
            ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  Future<void> _editJob(
    BuildContext context,
    VoidCallback changed, {
    ConfigMap? row,
    String? origin,
  }) async {
    final id = managementText(row?['job_id']);
    final active = row == null || row['job_type'] == 'active_agent';
    final saved = managementOptional(row?['payload']);
    await editLiveConfiguration(
      context,
      '计划任务',
      (
        values: {
          'name': row?['name'] ?? '',
          'timezone': row?['timezone'] ?? '',
          'enabled': row?['enabled'] ?? true,
          'cron_expression': row?['cron_expression'] ?? '',
          if (active) ...{
            'session': origin ?? saved['session'] ?? '',
            'note': row?['note'] ?? '',
            'run_once': row?['run_once'] ?? false,
            'run_at': row?['run_at'] ?? '',
            'persona_id': saved['persona_id'] ?? '',
            'provider_id': saved['provider_id'] ?? '',
          } else
            'description': row['description'] ?? '',
        },
        schema: {
          'name': {'description': '任务名称'},
          'timezone': {'description': '时区（IANA，可留空）'},
          'enabled': {'description': '启用'},
          'cron_expression': {'description': 'Cron 表达式'},
          if (active) ...{
            'session': {'description': '目标会话 UMO'},
            'note': {'description': '任务内容', 'type': 'text'},
            'run_once': {'description': '仅执行一次'},
            'run_at': {'description': '执行时间（ISO 8601）'},
            'persona_id': {'description': '人格 ID'},
            'provider_id': {'description': '模型 ID'},
          },
        },
      ),
      (fields) async {
        if (managementText(fields['name']) == null ||
            (fields['run_once'] == true
                ? DateTime.tryParse('${fields['run_at']}') == null
                : managementText(fields['cron_expression']) == null)) {
          throw const AstrBotApiException(AstrBotApiProblem.rejected);
        }
        if (id != null)
          requireSameConfig(
            row,
            (await repo.jobs()).where((job) => job['job_id'] == id).firstOrNull,
          );
        if (active) {
          final persona = managementText(fields['persona_id']);
          final provider = managementText(fields['provider_id']);
          if (id == null) {
            if (persona == null) fields.remove('persona_id');
            if (provider == null) fields.remove('provider_id');
          } else {
            fields['payload'] = {
              'persona_id': persona,
              'provider_id': provider,
            };
          }
        }
        await repo.saveJob(fields, id: id);
        changed();
      },
      onResultUnknown: changed,
    );
  }

  Future<void> mcp(BuildContext context) => pushPreviewPage(
    context,
    title: 'MCP',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: 'MCP',
      load: repo.mcp,
      name: adminTitle,
      detail: (row) => row['active'] != true
          ? '已停用'
          : row['connected'] == true
          ? '已连接'
          : '未连接',
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新增 MCP 服务',
          onTap: () => run(() => _editMcp(context, reload)),
        ),
        PreviewRow(
          label: '从 ModelScope 同步',
          onTap: () => run(() async {
            final token = await adminInput<String>(
              context,
              'ModelScope 访问令牌',
              secret: true,
            );
            if (token == null || token.trim().isEmpty || !context.mounted)
              return;
            if (!await confirmChatDelete(
                  context,
                  '同步 ModelScope MCP 服务？',
                  '将通过当前 AstrBot 实例同步服务配置。',
                  confirmLabel: '同步',
                ) ||
                !context.mounted)
              return;
            await repo.syncMcp(token.trim());
            reload();
          }),
        ),
      ],
      open: (context, row, changed) async {
        final id = adminId(row, 'name');
        var enabled = row['active'] == true;
        final tools = row['tools'];
        await openAdminActions(
          context,
          id,
          (context, run, redraw) => [
            if (tools is List)
              PreviewRow(
                label: '已注册工具',
                detail: tools.whereType<String>().join('、'),
              ),
            PreviewRow(
              label: '编辑服务配置',
              onTap: () => run(() => _editMcp(context, changed, id: id)),
            ),
            PreviewRow(
              label: enabled ? '停用服务' : '启用服务',
              onTap: () => run(() async {
                await repo.toggleMcp(id, !enabled);
                changed();
                enabled = !enabled;
                redraw();
              }),
            ),
            PreviewRow(
              label: '测试服务连接',
              onTap: () => run(() async {
                await repo.testMcp(id);
                if (context.mounted)
                  await dashboardMessage(context, '服务器完成 MCP 连接测试。');
              }),
            ),
            PreviewRow(
              label: '删除 MCP 服务',
              onTap: () => run(
                () => _remove(context, '删除 MCP 服务？', id, changed, () async {
                  await repo.deleteMcp(id);
                  return true;
                }),
              ),
            ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  ConfigMap? _mcpConfig(List<ConfigMap> rows, String id) {
    final row = rows.where((row) => row['name'] == id).firstOrNull;
    if (row == null) return null;
    return {...row}..removeWhere(
      (key, _) => const {'tools', 'connected', 'errlogs'}.contains(key),
    );
  }

  Future<void> _editMcp(
    BuildContext context,
    VoidCallback changed, {
    String? id,
  }) async {
    final fields = id == null ? null : _mcpConfig(await repo.mcp(), id);
    if (!context.mounted) return;
    if (id != null && fields == null)
      throw const AstrBotApiException(AstrBotApiProblem.notFound);
    String? transport;
    if (fields == null) {
      transport = await chatOptions(context, 'MCP 连接方式', {
        'http': 'HTTP 或 SSE',
        'stdio': '服务端标准输入输出',
      });
      if (transport == null || !context.mounted) return;
    }
    final local =
        transport == 'stdio' || fields?.containsKey('command') == true;
    final data =
        fields ??
        {
          'name': '',
          'active': true,
          if (local) ...{
            'command': '',
            'args': <String>[],
            'env': <String, dynamic>{},
          } else ...{
            'url': '',
            'headers': <String, dynamic>{},
          },
        };
    await editLiveConfiguration(
      context,
      'MCP 服务',
      (
        values: data,
        schema: {
          'name': {'description': '服务名称', 'readonly': id != null},
          'active': {'description': '启用'},
          if (!local) 'url': {'description': 'HTTP 或 SSE 地址'},
          if (local) 'command': {'description': '服务端启动命令'},
          if (local) 'args': {'type': 'list', 'description': '命令参数'},
          if (!local)
            'headers': {'type': 'secret_dict', 'description': '替换请求头 JSON'},
          if (local)
            'env': {'type': 'secret_dict', 'description': '替换环境变量 JSON'},
        },
      ),
      (values) async {
        if (managementText(values['name']) == null ||
            managementText(values['url']) == null &&
                managementText(values['command']) == null) {
          throw const AstrBotApiException(AstrBotApiProblem.rejected);
        }
        if (id != null)
          requireSameConfig(fields, _mcpConfig(await repo.mcp(), id));
        await repo.saveMcp(values, id: id);
        changed();
      },
      onResultUnknown: changed,
    );
  }

  Future<void> templates(BuildContext context) => pushPreviewPage(
    context,
    title: '文转图模板',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '文转图模板',
      load: () async {
        final active = (await repo.activeTemplate())['active_template'];
        return [
          for (final row in await repo.templates())
            {...row, 'active': row['name'] == active},
        ];
      },
      name: adminTitle,
      detail: (row) => row['active'] == true ? '当前模板' : null,
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新建模板',
          onTap: () => run(() async {
            final name = await chatText(context, '模板名称');
            if (name == null || !context.mounted) return;
            final text = await adminInput<String>(
              context,
              'HTML 内容',
              multiline: true,
            );
            if (text == null || text.trim().isEmpty || !context.mounted) return;
            await repo.saveTemplate(name, text, create: true);
            reload();
          }),
        ),
        PreviewRow(
          label: '重置默认模板',
          onTap: () => run(() async {
            if (!await confirmChatDelete(
                  context,
                  '重置默认模板？',
                  '对默认模板的自定义内容会被清除。',
                  confirmLabel: '重置',
                ) ||
                !context.mounted)
              return;
            await repo.resetTemplate();
            reload();
          }),
        ),
      ],
      open: (context, row, changed) async {
        final name = adminId(row, 'name');
        var active = row['active'] == true;
        await openAdminActions(
          context,
          name,
          (context, run, redraw) => [
            PreviewRow(
              label: '编辑 HTML',
              onTap: () => run(() async {
                final original = await repo.template(name);
                if (!context.mounted) return;
                final text = await adminInput<String>(
                  context,
                  'HTML 内容',
                  initial: original['content'] as String? ?? '',
                  multiline: true,
                );
                if (text == null || !context.mounted) return;
                requireSameConfig(original, await repo.template(name));
                await repo.saveTemplate(name, text, create: false);
              }),
            ),
            if (!active)
              PreviewRow(
                label: '设为当前模板',
                onTap: () => run(() async {
                  await repo.selectTemplate(name);
                  changed();
                  active = true;
                  redraw();
                }),
              ),
            if (row['is_default'] != true)
              PreviewRow(
                label: '删除模板',
                onTap: () => run(
                  () => _remove(context, '删除文转图模板？', name, changed, () async {
                    await repo.deleteTemplate(name);
                    return true;
                  }),
                ),
              ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  static Future<void> _remove(
    BuildContext context,
    String title,
    String label,
    VoidCallback changed,
    Future<bool> Function() remove,
  ) async {
    if (!await confirmChatDelete(context, title, label) || !context.mounted)
      return;
    if (await remove()) {
      changed();
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}
