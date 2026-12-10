// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/management/live_core_management_repository.dart';
import '../../data/management/live_plugin_management_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import 'live_admin_widgets.dart';
import 'live_core_management_page.dart' show adminTitle;
import 'plugin_workbench_page.dart';

enum PluginAdmin { installed, market }

Future<void> openLivePluginWorkbench(
  BuildContext context,
  DashboardSession session, {
  void Function(String plugin, String view)? onOpenPluginView,
  VoidCallback? onOpenWebUi,
}) => openPluginWorkbench(
  context,
  session.pluginWorkbench,
  onOpenPage: (context, page) {
    if (onOpenPluginView == null) {
      unawaited(dashboardMessage(context, '请在 AstrBot WebUI 的插件工作区打开该页面。'));
    } else if (session.verifiedChannel != null) {
      onOpenPluginView(page.plugin, page.name);
    }
  },
  onOpenWebUi: session.profile.canOpenWebUi ? onOpenWebUi : null,
);

Future<void> openPluginAdministration(
  BuildContext context,
  DashboardSession session,
  PluginAdmin area, {
  void Function(String plugin, String view)? openPluginView,
}) async {
  if (session.verifiedChannel == null) {
    await dashboardMessage(context, AstrBotApiProblem.unavailable.message);
    return;
  }
  final pages = _PluginPages(
    LivePluginManagementRepository(session.scopedSdk()),
    openPluginView,
    () {
      session.pluginWorkbench.invalidate();
      unawaited(session.overviewRepository.refresh(force: true));
    },
  );
  switch (area) {
    case PluginAdmin.installed:
      await pages.installed(context);
    case PluginAdmin.market:
      await pages.market(context);
  }
}

class _PluginPages {
  const _PluginPages(this.repo, this.openPluginView, this.refreshOverview);
  final LivePluginManagementRepository repo;
  final void Function(String plugin, String view)? openPluginView;
  final VoidCallback refreshOverview;

  static const _zip = XTypeGroup(
    label: 'ZIP',
    extensions: ['zip'],
    mimeTypes: ['application/zip', 'application/x-zip-compressed'],
    uniformTypeIdentifiers: ['public.zip-archive'],
  );

  static String _pluginId(ConfigMap row, {bool failed = false}) =>
      (failed
          ? managementText(row['id'] ?? row['root_dir_name'] ?? row['name'])
          : installedPluginId(row)) ??
      (throw const AstrBotApiException(AstrBotApiProblem.invalidResponse));

  Future<void> installed(
    BuildContext context, {
    bool failed = false,
    VoidCallback? onChanged,
  }) => pushPreviewPage(
    context,
    title: failed ? '加载失败的插件' : '已安装插件',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: failed ? '加载失败的插件' : '已安装插件',
      load: failed ? repo.revisionsWithErrors : repo.installed,
      name: adminTitle,
      detail: (row) => managementText(row['version']),
      onChanged: onChanged ?? refreshOverview,
      controls: failed
          ? null
          : (context, run, reload) => [
              PreviewRow(
                label: '安装插件',
                onTap: () => run(() => _install(context, reload)),
              ),
              PreviewRow(
                label: '更新全部插件',
                onTap: () => run(() async {
                  final rows = await repo.installed();
                  final targets = [
                    for (final row in rows)
                      if (row['updates_enabled'] == true) _pluginId(row),
                  ];
                  if (!context.mounted) return;
                  if (targets.isEmpty) {
                    await dashboardMessage(context, '没有支持服务端更新的已安装插件。');
                    return;
                  }
                  if (!await confirmChatDelete(
                        context,
                        '批量更新插件？',
                        '服务器将检查并处理 ${targets.length} 个插件。',
                        confirmLabel: '更新',
                      ) ||
                      !context.mounted)
                    return;
                  await _showUpdate(context, repo.update(ids: targets), reload);
                }),
              ),
              PreviewRow(
                label: '加载失败的插件',
                onTap: () => run(
                  () => installed(context, failed: true, onChanged: reload),
                ),
              ),
              PreviewRow(
                label: '插件市场',
                onTap: () => run(() => market(context, onInstalled: reload)),
              ),
            ],
      open: (context, row, changed) =>
          _details(context, row, changed, failed: failed),
    ),
  );

  Future<void> _install(BuildContext context, VoidCallback reload) async {
    final method = await chatOptions(context, '安装方式', {
      'git': 'Git 仓库',
      'url': 'ZIP 下载链接',
      'zip': '上传 ZIP',
    });
    if (method == null || !context.mounted) return;
    if (method == 'zip') {
      final file = await _pickZip(context);
      if (file == null || !context.mounted) return;
      if (!await confirmChatDelete(
            context,
            '安装插件？',
            file.name,
            confirmLabel: '安装',
          ) ||
          !context.mounted)
        return;
      await repo.installZip(file);
    } else {
      final input = await adminInput<String>(
        context,
        method == 'git' ? 'Git 仓库 HTTPS 地址' : 'ZIP 下载地址',
        parse: _httpUrl,
      );
      if (input == null || !context.mounted) return;
      final git = method == 'git';
      String? ref;
      if (git) {
        final selected = await adminInput<String>(context, '分支或标签（留空使用默认）');
        if (selected == null || !context.mounted) return;
        ref = managementText(selected);
        if (ref == null) {
          final result = managementObject(await repo.validate(input));
          if (!context.mounted) return;
          if (result['astrbot_version_supported'] == false) {
            await dashboardMessage(context, '服务器版本与插件要求不符。');
            return;
          }
        }
      }
      if (!await confirmChatDelete(
            context,
            '安装插件？',
            input,
            confirmLabel: '安装',
          ) ||
          !context.mounted)
        return;
      await repo.install(input, git: git, ref: ref);
    }
    reload();
    if (context.mounted) await dashboardMessage(context, '服务器已完成安装请求。');
  }

  Future<XFile?> _pickZip(BuildContext context) async {
    try {
      return await openFile(acceptedTypeGroups: const [_zip]);
    } on PlatformException {
      if (context.mounted) await dashboardMessage(context, '无法读取所选 ZIP。');
      return null;
    }
  }

  Future<void> _details(
    BuildContext context,
    ConfigMap row,
    VoidCallback changed, {
    required bool failed,
  }) async {
    final id = _pluginId(row, failed: failed);
    var info = failed ? row : await repo.plugin(id);
    if (!context.mounted) return;
    await openAdminActions(
      context,
      adminTitle(row),
      (context, run, redraw) => [
        PreviewRow(label: '插件 ID', detail: id),
        if (managementText(info['version']) case final version?)
          PreviewRow(label: '版本', value: version),
        if (failed) ...[
          const PreviewRow(label: '加载状态', value: '失败'),
          PreviewRow(
            label: '尝试更新后恢复',
            onTap: () => run(() async {
              if (!await confirmChatDelete(
                    context,
                    '更新加载失败的插件？',
                    id,
                    confirmLabel: '更新',
                  ) ||
                  !context.mounted)
                return;
              await _showUpdate(context, repo.update(id: id), changed);
              if (context.mounted) Navigator.of(context).pop();
            }),
          ),
        ],
        if (!failed) ...[
          PreviewRow(
            label: info['activated'] == true ? '停用插件' : '启用插件',
            onTap: () => run(() async {
              await repo.enable(id, info['activated'] != true);
              changed();
              info = await repo.plugin(id);
              redraw();
            }),
          ),
          PreviewRow(
            label: '编辑插件配置',
            onTap: () => run(() => _editConfiguration(context, id, changed)),
          ),
          PreviewRow(
            label: '查看说明',
            onTap: () => run(() => _doc(context, id, false)),
          ),
          PreviewRow(
            label: '查看更新记录',
            onTap: () => run(() => _doc(context, id, true)),
          ),
          PreviewRow(
            label: '插件页面',
            onTap: () => run(() => _pluginPages(context, id)),
          ),
          if (info['updates_enabled'] == true)
            PreviewRow(
              label: '更新插件',
              onTap: () => run(() async {
                if (!await confirmChatDelete(
                      context,
                      '更新插件？',
                      id,
                      confirmLabel: '更新',
                    ) ||
                    !context.mounted)
                  return;
                await _showUpdate(context, repo.update(id: id), changed);
                info = await repo.plugin(id);
                redraw();
              }),
            ),
          if (info['updates_enabled'] == true)
            PreviewRow(
              label: '重新安装当前插件',
              onTap: () => run(() async {
                if (!await confirmChatDelete(
                      context,
                      '重新安装插件？',
                      id,
                      confirmLabel: '重新安装',
                    ) ||
                    !context.mounted)
                  return;
                await _showUpdate(
                  context,
                  repo.update(id: id, reinstall: true),
                  changed,
                );
                info = await repo.plugin(id);
                redraw();
              }),
            ),
          PreviewRow(
            label: '绑定更新来源',
            onTap: () => run(() async {
              if (await _bind(context, id)) {
                changed();
                if (!context.mounted) return;
                info = await repo.plugin(id);
                redraw();
              }
            }),
          ),
          PreviewRow(
            label: '日志级别',
            onTap: () => run(() async {
              final value = await chatOptions(context, '插件日志级别', {
                '': '继承系统级别',
                for (final level in [
                  'DEBUG',
                  'INFO',
                  'WARNING',
                  'ERROR',
                  'CRITICAL',
                ])
                  level: level,
              });
              if (value != null)
                await repo.logLevel(id, value.isEmpty ? null : value);
            }),
          ),
        ],
        PreviewRow(
          label: '重载插件',
          onTap: () => run(() async {
            await repo.reload(id, failed: failed);
            changed();
            if (!context.mounted) return;
            if (failed) {
              Navigator.of(context).pop();
            } else {
              info = await repo.plugin(id);
              if (!context.mounted) return;
              redraw();
              await dashboardMessage(context, '服务器已处理重载请求。');
            }
          }),
        ),
        PreviewRow(
          label: '卸载插件',
          onTap: () => run(() => _uninstall(context, id, failed, changed)),
        ),
      ],
      onResultUnknown: changed,
    );
  }

  Future<void> _editConfiguration(
    BuildContext context,
    String id,
    VoidCallback changed,
  ) async {
    final original = await repo.configuration(id);
    if (!context.mounted) return;
    await editLiveConfiguration(
      context,
      '插件配置',
      (values: original.values, schema: original.schema),
      (next) async {
        requireSameConfig(
          original.values,
          (await repo.configuration(id)).values,
        );
        await repo.storeConfiguration(id, next);
        changed();
      },
      files: (context, field, value) => _configFiles(context, id, field, value),
      pluginTranslations: original.i18n,
      onResultUnknown: changed,
    );
  }

  Future<List<String>?> _configFiles(
    BuildContext context,
    String id,
    String field,
    Object? value,
  ) async {
    final selected = value is List
        ? value.whereType<String>().toSet()
        : <String>{};
    var files = await repo.files(id, field);
    final persisted = await repo.configuration(id);
    Object? cursor = persisted.values;
    for (final part in field.split('.')) {
      cursor = cursor is Map ? cursor[part] : null;
    }
    final referenced = cursor is List
        ? cursor.whereType<String>().toSet()
        : <String>{};
    if (!context.mounted) return null;
    return Navigator.of(context).push<List<String>>(
      CupertinoPageRoute(
        builder: (_) => _PluginFileSelector(
          field: field,
          initial: selected,
          openFiles: files,
          referenced: referenced,
          upload: () async {
            final picked = await openFiles();
            if (picked.isEmpty)
              return (files: files, added: <String>[], rejected: 0);
            final names = files.map((path) => path.split('/').last).toSet();
            final duplicate = picked.any(
              (file) => !names.add(file.name.trim()),
            );
            if (!context.mounted ||
                duplicate &&
                    !await confirmChatDelete(
                      context,
                      '替换同名文件？',
                      '上传会覆盖同一配置字段下的同名文件。',
                      confirmLabel: '替换',
                    )) {
              return (files: files, added: <String>[], rejected: 0);
            }
            final report = managementObject(
              await repo.uploadFiles(id, field, picked),
            );
            final errors = report['errors'];
            files = await repo.files(id, field);
            final uploaded = report['uploaded'];
            return (
              files: files,
              added: uploaded is List
                  ? uploaded.whereType<String>().toList()
                  : <String>[],
              rejected: errors is List ? errors.length : 0,
            );
          },
          remove: (path) async {
            await repo.removeFile(id, path);
            files = await repo.files(id, field);
            return files;
          },
        ),
      ),
    );
  }

  Future<void> _uninstall(
    BuildContext context,
    String id,
    bool failed,
    VoidCallback changed,
  ) async {
    final cleanup = await chatOptions(context, '卸载时保留数据', {
      'retain': '保留配置和数据',
      'config': '同时删除配置',
      'data': '同时删除数据',
      'all': '同时删除配置和数据',
    });
    if (cleanup == null || !context.mounted) return;
    if (!await confirmChatDelete(context, '卸载插件？', id, confirmLabel: '卸载') ||
        !context.mounted)
      return;
    await repo.uninstall(
      id,
      failed: failed,
      config: cleanup == 'config' || cleanup == 'all',
      data: cleanup == 'data' || cleanup == 'all',
    );
    changed();
    if (context.mounted) Navigator.of(context).pop();
  }

  Future<void> _doc(BuildContext context, String id, bool changelog) async {
    final content = await repo.readDocument(id, changelog: changelog);
    if (context.mounted)
      await openChatDocument(context, changelog ? '更新记录' : '插件说明', content);
  }

  Future<void> _pluginPages(BuildContext context, String id) => pushPreviewPage(
    context,
    title: '插件页面',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '插件页面',
      load: () => repo.pages(id),
      name: adminTitle,
      detail: (row) => managementText(row['description']),
      open: (context, row, _) async {
        final view = managementText(row['page_name']);
        if (view != null && openPluginView != null) {
          openPluginView!(id, view);
        } else {
          await dashboardMessage(context, '请从管理页打开 WebUI，在插件工作区选择该页面。');
        }
      },
    ),
  );

  Future<void> market(BuildContext context, {VoidCallback? onInstalled}) {
    String? registry;
    var refresh = false;
    return pushPreviewPage(
      context,
      title: '插件市场',
      builder: (_) => LiveAdminCatalog<ConfigMap>(
        title: '插件市场',
        load: () {
          final force = refresh;
          refresh = false;
          return repo.market(registry: registry, refresh: force);
        },
        name: (row) =>
            managementText(row['display_name']) ??
            managementText(row['name']) ??
            managementText(row['market_id']) ??
            '未命名插件',
        detail: (row) =>
            managementText(row['description']) ?? managementText(row['desc']),
        controls: (context, run, reload) => [
          PreviewRow(
            label: '选择插件源',
            onTap: () => run(() async {
              final sources = await repo.sources();
              if (!context.mounted) return;
              final selected = await chatOptions(context, '插件源', {
                '': '官方市场',
                for (final item in sources)
                  if (managementText(item['url']) case final url?)
                    url: managementText(item['name']) ?? url,
              });
              if (selected == null) return;
              registry = selected.isEmpty ? null : selected;
              reload();
            }),
          ),
          PreviewRow(label: '管理插件源', onTap: () => run(() => _sources(context))),
          PreviewRow(
            label: '重新获取市场',
            onTap: () {
              refresh = true;
              reload();
            },
          ),
        ],
        open: (context, row, _) => _marketDetail(
          context,
          row,
          registry,
          onInstalled ?? refreshOverview,
        ),
      ),
    );
  }

  Future<void> _marketDetail(
    BuildContext context,
    ConfigMap row,
    String? registry,
    VoidCallback onInstalled,
  ) async {
    final repository = managementText(
      row['repo'] ?? row['repo_url'] ?? row['repository'] ?? row['url'],
    );
    final package = managementText(row['download_url'] ?? row['zip_url']);
    final title =
        managementText(row['display_name']) ??
        managementText(row['name']) ??
        '插件详情';
    final marketId = managementText(row['market_id'] ?? row['id']);
    final range = managementText(row['astrbot_version']);
    await openAdminActions(
      context,
      title,
      (context, run, _) => [
        if (managementText(row['desc'] ?? row['description'])
            case final description?)
          PreviewRow(label: '说明', detail: description),
        if (range != null)
          PreviewRow(
            label: '检查版本要求',
            value: range,
            onTap: () => run(() async {
              final result = managementObject(await repo.verifyVersion(range));
              if (context.mounted)
                await dashboardMessage(
                  context,
                  result['supported'] == true ? '服务器版本符合要求。' : '服务器版本与插件要求不符。',
                );
            }),
          ),
        if (repository != null || package != null)
          PreviewRow(
            label: '安装此插件',
            onTap: () => run(() async {
              if (!await confirmChatDelete(
                    context,
                    '安装此插件？',
                    title,
                    confirmLabel: '安装',
                  ) ||
                  !context.mounted)
                return;
              await repo.install(
                _httpUrl(package ?? repository!),
                git: package == null,
                registry: registry,
                marketId: marketId,
              );
              onInstalled();
              if (context.mounted)
                await dashboardMessage(context, '服务器已完成安装请求。');
            }),
          ),
      ],
      onResultUnknown: onInstalled,
    );
  }

  Future<void> _sources(BuildContext context) => pushPreviewPage(
    context,
    title: '插件源',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '插件源',
      load: repo.sources,
      name: (row) =>
          managementText(row['name']) ?? managementText(row['url']) ?? '插件源',
      controls: (context, run, reload) => [
        PreviewRow(
          label: '新增插件源',
          onTap: () => run(() async {
            final name = await chatText(context, '插件源名称');
            if (name == null || !context.mounted) return;
            final url = await adminInput<String>(
              context,
              '插件源地址',
              parse: _httpUrl,
            );
            if (url == null || !context.mounted) return;
            await repo.addSource(name, url);
            reload();
          }),
        ),
      ],
      open: (context, row, changed) async {
        final id = _sourceId(row);
        final action = await chatOptions(context, adminTitle(row), {
          'edit': '编辑插件源',
          'delete': '删除插件源',
        });
        if (!context.mounted) return;
        switch (action) {
          case 'delete':
            if (await confirmChatDelete(context, '删除插件源？', id) &&
                context.mounted) {
              await repo.removeSource(id);
              changed();
            }
          case 'edit':
            final original = await repo.sources();
            if (!context.mounted) return;
            final name = await chatText(
              context,
              '插件源名称',
              initial: managementText(row['name']) ?? '',
            );
            if (name == null || !context.mounted) return;
            final url = await adminInput<String>(
              context,
              '插件源地址',
              initial: managementText(row['url']) ?? '',
              parse: _httpUrl,
            );
            if (url == null) return;
            requireSameConfig(original, await repo.sources());
            await repo.storeSources([
              for (final item in original)
                _sourceId(item) == id
                    ? {...item, 'name': name, 'url': url}
                    : item,
            ]);
            changed();
        }
      },
    ),
  );

  Future<bool> _bind(BuildContext context, String id) async {
    final options = await repo.sources();
    if (!context.mounted) return false;
    final registry = await chatOptions(context, '绑定更新来源', {
      'repository': '插件原始 Git 仓库',
      '': '官方市场',
      for (final item in options)
        if (managementText(item['url']) case final url?)
          url: managementText(item['name']) ?? url,
    });
    if (registry == null || !context.mounted) return false;
    if (registry == 'repository') {
      await repo.bindSource(id, method: 'repository');
      return true;
    }
    final source = registry.isEmpty ? null : registry;
    final choices = await repo.market(registry: source);
    if (!context.mounted) return false;
    final marketId = await chatOptions(context, '选择市场插件', {
      for (final item in choices)
        if (managementText(item['market_id'] ?? item['id']) case final id?)
          id: managementText(item['display_name']) ?? id,
    });
    if (marketId == null || !context.mounted) return false;
    await repo.bindSource(
      id,
      registry: source,
      marketId: marketId,
      method: 'market',
    );
    return true;
  }

  static String _sourceId(ConfigMap row) =>
      managementText(row['id'] ?? row['url'] ?? row['name']) ??
      (throw const AstrBotApiException(AstrBotApiProblem.invalidResponse));

  static String _httpUrl(String input) {
    final value = input.trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException();
    }
    return value;
  }

  static Future<void> _showUpdate(
    BuildContext context,
    Future<Object?> request,
    VoidCallback changed,
  ) async {
    final result = await request;
    changed();
    if (!context.mounted) return;
    final data = managementOptional(result);
    final results = data['results'];
    final count =
        data['failed_count'] ??
        (results is List
            ? results.where((row) => row is Map && row['status'] != 'ok').length
            : null);
    await dashboardMessage(
      context,
      count is int && count > 0 ? '有 $count 个插件更新失败。' : '服务器已处理更新请求。',
    );
  }
}

class _PluginFileSelector extends StatefulWidget {
  const _PluginFileSelector({
    required this.field,
    required this.initial,
    required this.openFiles,
    required this.referenced,
    required this.upload,
    required this.remove,
  });
  final String field;
  final Set<String> initial;
  final List<String> openFiles;
  final Set<String> referenced;
  final Future<({List<String> files, List<String> added, int rejected})>
  Function()
  upload;
  final Future<List<String>> Function(String) remove;

  @override
  State<_PluginFileSelector> createState() => _PluginFileSelectorState();
}

class _PluginFileSelectorState extends State<_PluginFileSelector> {
  late final _selection = {...widget.initial};
  late var _files = widget.openFiles;
  bool _busy = false;

  Future<void> _run(AdminOperation operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } on PlatformException {
      if (mounted) await dashboardMessage(context, '无法读取所选文件。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.field,
    trailing: CupertinoButton(
      onPressed: _busy
          ? null
          : () => Navigator.of(context).pop(_selection.toList()),
      child: const Text('确定'),
    ),
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(
            label: '上传文件',
            onTap: () => _run(() async {
              final updated = await widget.upload();
              if (!context.mounted) return;
              _files = updated.files;
              _selection.addAll(updated.added);
              if (updated.rejected > 0) {
                await dashboardMessage(
                  context,
                  '有 ${updated.rejected} 个文件未上传。',
                );
              }
            }),
          ),
          if (_busy) const Center(child: CupertinoActivityIndicator()),
          for (final path in {..._files, ..._selection})
            PreviewRow(
              label: path.split('/').last,
              selected: _selection.contains(path),
              onTap: _busy
                  ? null
                  : () => setState(() {
                      if (!_selection.add(path)) _selection.remove(path);
                    }),
            ),
          if (_files.any(
            (path) =>
                !widget.referenced.contains(path) && !_selection.contains(path),
          ))
            PreviewRow(
              label: '删除未引用文件',
              onTap: () => _run(() async {
                final path = await chatOptions(context, '删除未引用文件', {
                  for (final path in _files)
                    if (!widget.referenced.contains(path) &&
                        !_selection.contains(path))
                      path: path.split('/').last,
                });
                if (path == null || !context.mounted) return;
                if (await confirmChatDelete(context, '删除服务器文件？', path))
                  _files = await widget.remove(path);
              }),
            ),
        ],
      ),
    ],
  );
}
