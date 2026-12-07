// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/management/live_core_management_repository.dart';
import '../../data/management/live_maintenance_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../conversations/chat_download.dart';
import '../management/live_admin_pagination.dart';
import '../management/live_admin_widgets.dart';
import '../management/live_content_page.dart'
    show managementZip, pickManagementFiles;
import '../management/live_core_management_page.dart' show adminId;

enum MaintenanceArea { backups, traces, updates, storage, network, changelog }

Future<void> openLiveMaintenance(
  BuildContext context,
  DashboardSession session,
  MaintenanceArea area,
) async {
  if (session.verifiedChannel == null) {
    await dashboardMessage(context, AstrBotApiProblem.unavailable.message);
    return;
  }
  final pages = _MaintenancePages(
    LiveMaintenanceRepository(session.scopedSdk()),
  );
  await switch (area) {
    MaintenanceArea.backups => pages.backups(context),
    MaintenanceArea.traces => pages.traces(context),
    MaintenanceArea.updates => pages.updates(context),
    MaintenanceArea.storage => pages.storage(context),
    MaintenanceArea.network => pages.network(context),
    MaintenanceArea.changelog => pages.changelog(context),
  };
}

class _MaintenancePages {
  const _MaintenancePages(this.repo);
  final LiveMaintenanceRepository repo;

  Future<void> backups(BuildContext context) => pushPreviewPage(
    context,
    title: '备份与恢复',
    builder: (_) => LiveAdminPagination(
      title: '备份与恢复',
      load: (page, _) => repo.backups(page),
      name: (row) => adminId(row, 'filename'),
      detail: (row) =>
          managementText(row['exported_at']) ??
          managementText(row['astrbot_version']),
      controls: (context, run, changed, _) => [
        PreviewRow(
          label: '创建服务器备份',
          onTap: () => run(() async {
            final result = await repo.createBackup();
            changed();
            if (context.mounted)
              await _backupTask(context, adminId(result, 'task_id'));
          }),
        ),
        PreviewRow(
          label: '上传备份 ZIP',
          onTap: () => run(() => _uploadBackup(context, changed)),
        ),
        PreviewRow(
          label: '查询备份任务',
          onTap: () => run(() async {
            final id = await chatText(context, '任务 ID');
            if (id != null && context.mounted) await _backupTask(context, id);
          }),
        ),
      ],
      open: (context, row, changed) async {
        final name = adminId(row, 'filename');
        await openAdminActions(
          context,
          name,
          (context, run, _) => [
            PreviewRow(
              label: '下载备份',
              onTap: () => run(
                () => saveChatDownload(
                  context,
                  name,
                  (options) => repo.download(name, options),
                ),
              ),
            ),
            PreviewRow(
              label: '重命名',
              onTap: () => run(() async {
                final next = await chatText(context, '备份名称', initial: name);
                if (next == null || next == name || !context.mounted) return;
                await repo.renameBackup(name, next);
                changed();
                if (context.mounted) Navigator.of(context).pop();
              }),
            ),
            PreviewRow(
              label: '预检查与恢复',
              onTap: () => run(() => _restore(context, name, changed)),
            ),
            PreviewRow(
              label: '删除服务器备份',
              onTap: () => run(() async {
                if (!await confirmChatDelete(context, '删除服务器备份？', name) ||
                    !context.mounted)
                  return;
                await repo.deleteBackup(name);
                changed();
                if (context.mounted) Navigator.of(context).pop();
              }),
            ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  Future<void> _uploadBackup(BuildContext context, VoidCallback changed) async {
    final files = await pickManagementFiles(
      context,
      types: const [managementZip],
    );
    if (files.isEmpty || !context.mounted) return;
    if (files.length != 1) {
      await dashboardMessage(context, '请选择一个备份 ZIP。');
      return;
    }
    final file = files.single;
    final cancel = CancelToken();
    final progress = ValueNotifier<double?>(null);
    final navigator = Navigator.of(context, rootNavigator: true);
    final dialog = CupertinoDialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ValueListenableBuilder<double?>(
        valueListenable: progress,
        builder: (_, value, _) => CupertinoAlertDialog(
          title: const Text('上传备份'),
          content: value == null
              ? const CupertinoActivityIndicator()
              : Text('${(value * 100).floor()}%'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => cancel.cancel(),
              child: const Text('取消'),
            ),
          ],
        ),
      ),
    );
    var closing = false;
    final closed = navigator.push(dialog).whenComplete(() {
      if (!closing) cancel.cancel();
    });
    String? name;
    String? error;
    try {
      final result = await repo.uploadBackup(
        file,
        cancel,
        (value) => progress.value = value,
      );
      changed();
      name = adminId(result, 'filename');
    } on AstrBotApiException catch (failure) {
      if (failure.problem == AstrBotApiProblem.resultUnknown) changed();
      if (!cancel.isCancelled ||
          failure.problem == AstrBotApiProblem.resultUnknown) {
        error = failure.problem.message;
      }
    } on FileSystemException {
      if (!cancel.isCancelled) error = '无法读取所选 ZIP。';
    } finally {
      closing = true;
      if (navigator.mounted && dialog.isActive) navigator.removeRoute(dialog);
      await closed;
      await dialog.completed;
      progress.dispose();
    }
    if (context.mounted && (name != null || error != null)) {
      await dashboardMessage(context, error ?? '已上传 $name。');
    }
  }

  Future<void> _restore(
    BuildContext context,
    String name,
    VoidCallback changed,
  ) async {
    final check = await repo.checkBackup(name);
    if (!context.mounted) return;
    await openAdminActions(
      context,
      '恢复前检查',
      (context, run, _) => [
        PreviewRow(label: '备份文件', detail: name),
        PreviewRow(
          label: '检查结果',
          value: check['can_import'] == true ? '允许恢复' : '无法恢复',
        ),
        PreviewRow(
          label: '查看检查详情',
          onTap: () => _showJson(context, '检查详情', {
            for (final name in [
              'valid',
              'can_import',
              'version_status',
              'version_message',
              'warnings',
              'errors',
              'components',
            ])
              if (check.containsKey(name)) name: check[name],
          }),
        ),
        if (check['can_import'] == true)
          PreviewRow(
            label: '覆盖恢复',
            onTap: () => run(() async {
              if (!await confirmChatDelete(
                    context,
                    '覆盖当前实例的数据？',
                    '恢复 $name 会清空并替换服务器现有数据，操作不可撤销。',
                    confirmLabel: '覆盖恢复',
                  ) ||
                  !context.mounted)
                return;
              final fresh = await repo.checkBackup(name);
              requireSameConfig(check, fresh);
              final task = await repo.restoreBackup(name);
              changed();
              if (context.mounted)
                await _backupTask(context, adminId(task, 'task_id'));
            }),
          ),
      ],
      onResultUnknown: changed,
    );
  }

  Future<void> _backupTask(BuildContext context, String id) async {
    var state = await repo.backupState(id);
    if (!context.mounted) return;
    await openAdminActions(
      context,
      '备份任务',
      (context, run, redraw) => [
        PreviewRow(label: '任务 ID', detail: id),
        PreviewRow(label: '状态', value: _status(state['status'])),
        if (managementOptional(state['progress'])
            case {'current': final num current, 'total': final num total}
            when total > 0)
          PreviewRow(label: '进度', value: '$current / $total'),
        if (managementText(managementOptional(state['result'])['filename'])
            case final name?)
          PreviewRow(
            label: '下载备份',
            detail: name,
            onTap: () => run(
              () => saveChatDownload(
                context,
                name,
                (options) => repo.download(name, options),
              ),
            ),
          ),
        PreviewRow(
          label: '刷新任务',
          onTap: () => run(() async {
            state = await repo.backupState(id);
            redraw();
          }),
        ),
      ],
    );
  }

  Future<void> traces(BuildContext context) {
    var filters = 'all';
    return pushPreviewPage(
      context,
      title: 'Trace',
      builder: (_) => LiveAdminPagination(
        title: 'Trace',
        items: 'traces',
        search: true,
        load: (page, query) => repo.traces(
          page,
          query,
          errors: filters == 'errors',
          models: filters == 'models',
          plugins: filters == 'plugins',
        ),
        name: (row) =>
            managementText(row['title']) ??
            managementText(row['name']) ??
            adminId(row, 'trace_id'),
        detail: (row) => managementText(row['status']),
        controls: (context, run, _, resetPage) => [
          PreviewRow(
            label: '按类型筛选',
            onTap: () => run(() async {
              final result = await chatOptions(context, 'Trace 筛选', {
                'all': '全部',
                'errors': '仅含错误',
                'models': '包含模型调用',
                'plugins': '包含插件调用',
              });
              if (result == null || result == filters || !context.mounted) {
                return;
              }
              filters = result;
              resetPage();
            }),
          ),
          PreviewRow(
            label: '记录设置',
            onTap: () => run(() async {
              final enabled = await repo.traceEnabled();
              if (!context.mounted) return;
              final next = await chatOptions(context, 'Trace 记录', {
                true: enabled ? '已启用' : '启用',
                false: enabled ? '停用' : '已停用',
              });
              if (next != null && enabled != next && context.mounted)
                await repo.setTraceEnabled(next);
            }),
          ),
        ],
        open: (context, row, _) async {
          final trace = await repo.trace(adminId(row, 'trace_id'));
          if (context.mounted) await _showJson(context, 'Trace 详情', trace);
        },
      ),
    );
  }

  Future<void> updates(BuildContext context) => openAdminActions(
    context,
    '更新与依赖',
    (context, run, _) => [
      PreviewRow(
        label: '检查核心与面板版本',
        onTap: () => run(() async {
          final result = await repo.checkUpdate('core');
          final dashboard = await repo.checkUpdate('dashboard');
          if (context.mounted)
            await _showJson(context, '版本检查', {'核心': result, '面板': dashboard});
        }),
      ),
      PreviewRow(label: '选择核心版本', onTap: () => _releases(context)),
      PreviewRow(
        label: '同步面板资源',
        onTap: () => run(() async {
          if (!await confirmChatDelete(
                context,
                '同步 WebUI？',
                '面板资源会更新到当前核心版本。',
                confirmLabel: '同步',
              ) ||
              !context.mounted)
            return;
          await repo.updateDashboard();
          if (context.mounted) await dashboardMessage(context, '面板资源已同步。');
        }),
      ),
      PreviewRow(
        label: '查询更新任务',
        onTap: () => run(() async {
          final id = await chatText(context, '更新任务 ID');
          if (id != null && context.mounted) await _updateTask(context, id);
        }),
      ),
      PreviewRow(
        label: '安装 Python 依赖',
        onTap: () => run(() async {
          final package = await adminInput<String>(
            context,
            '包名或固定版本',
            parse: (value) {
              final trimmed = value.trim();
              if (!RegExp(
                r'^[a-zA-Z0-9][a-zA-Z0-9._-]*(==[a-zA-Z0-9][a-zA-Z0-9._+!-]*)?$',
              ).hasMatch(trimmed)) {
                throw const FormatException();
              }
              return trimmed;
            },
          );
          if (package == null || !context.mounted) return;
          final mirror = await adminInput<String>(
            context,
            'PyPI 索引地址（可留空）',
            parse: (input) => input.trim().isEmpty ? '' : _httpUrl(input),
          );
          if (mirror == null || !context.mounted) return;
          if (!await confirmChatDelete(
                context,
                '在服务器安装依赖？',
                package,
                confirmLabel: '安装',
              ) ||
              !context.mounted)
            return;
          await repo.installPip(package, mirror.isEmpty ? null : mirror);
          if (context.mounted) await dashboardMessage(context, '依赖安装完成。');
        }),
      ),
      PreviewRow(
        label: '重启核心',
        onTap: () => run(() async {
          if (!await confirmChatDelete(
                context,
                '重启 AstrBot？',
                '正在运行的任务和消息处理会中断。',
                confirmLabel: '重启',
              ) ||
              !context.mounted)
            return;
          await repo.restart();
          if (context.mounted) await dashboardMessage(context, '已发送重启请求。');
        }),
      ),
    ],
  );

  Future<void> _releases(BuildContext context) => pushPreviewPage(
    context,
    title: '核心版本',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: '核心版本',
      load: repo.releases,
      name: (row) => adminId(row, 'tag_name'),
      detail: (row) => managementText(row['published_at']),
      open: (context, row, _) async {
        final version = adminId(row, 'tag_name');
        await openAdminActions(
          context,
          version,
          (context, run, _) => [
            if (managementText(row['body']) case final detail?)
              PreviewRow(
                label: '版本说明',
                onTap: () => openChatDocument(context, version, detail),
              ),
            PreviewRow(
              label: '安装此版本',
              onTap: () => run(() async {
                if (!await confirmChatDelete(
                      context,
                      '更新 AstrBot 核心？',
                      '$version 将写入服务器。完成后可手动重启。',
                      confirmLabel: '更新',
                    ) ||
                    !context.mounted)
                  return;
                final task = await repo.startUpdate(version);
                if (context.mounted) await _updateTask(context, adminId(task));
              }),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _updateTask(BuildContext context, String id) async {
    var state = await repo.updateState(id);
    if (!context.mounted) return;
    await openAdminActions(
      context,
      '更新任务',
      (context, run, redraw) => [
        PreviewRow(label: '任务 ID', detail: id),
        PreviewRow(label: '状态', value: _status(state['status'])),
        if (state['overall_percent'] case final num percent)
          PreviewRow(label: '进度', value: '$percent%'),
        PreviewRow(
          label: '刷新任务',
          onTap: () => run(() async {
            state = await repo.updateState(id);
            redraw();
          }),
        ),
      ],
    );
  }

  Future<void> storage(BuildContext context) {
    const labels = {'cache': '临时文件', 'logs': '日志', 'traces': 'Trace 记录'};
    return pushPreviewPage(
      context,
      title: '服务器存储',
      builder: (_) => LiveAdminCatalog<MapEntry<String, String>>(
        title: '服务器存储',
        load: () async => labels.entries.toList(),
        name: (row) => row.value,
        controls: (context, run, _) => [
          PreviewRow(
            label: '查看存储占用',
            onTap: () => run(() async {
              final state = await repo.storage();
              if (context.mounted)
                await _showJson(context, '存储占用（字节）', {
                  for (final row in labels.entries)
                    row.value: managementOptional(state[row.key])['size_bytes'],
                });
            }),
          ),
        ],
        open: (context, row, _) async {
          if (!await confirmChatDelete(
                context,
                '清理${row.value}？',
                '清理会影响服务器上的现有数据。',
                confirmLabel: '清理',
              ) ||
              !context.mounted)
            return;
          final result = await repo.cleanupStorage(row.key);
          if (context.mounted)
            await dashboardMessage(
              context,
              '已释放 ${result['removed_bytes'] ?? 0} 字节，失败 ${result['failed_files'] ?? 0} 项。',
            );
        },
      ),
    );
  }

  Future<void> network(BuildContext context) => openAdminActions(
    context,
    '下载源诊断',
    (context, run, _) => [
      for (final (label, index, speed) in const [
        ('GitHub 代理连通性', false, false),
        ('GitHub 代理测速', false, true),
        ('PyPI 索引连通性', true, false),
        ('PyPI 索引测速', true, true),
      ])
        PreviewRow(
          label: label,
          onTap: () => run(() async {
            final address = await adminInput<String>(
              context,
              '服务地址',
              parse: _httpUrl,
            );
            if (address == null || !context.mounted) return;
            final result = await (index
                ? repo.indexProbe(address, speed: speed)
                : repo.proxyProbe(address, speed: speed));
            if (context.mounted) await _showJson(context, label, result);
          }),
        ),
    ],
  );

  Future<void> changelog(BuildContext context) => pushPreviewPage(
    context,
    title: '版本与公告',
    builder: (_) => LiveAdminCatalog<String>(
      title: '版本与公告',
      load: repo.changelogs,
      name: (version) => 'v$version',
      controls: (context, run, _) => [
        PreviewRow(
          label: '组件版本',
          onTap: () => run(() async {
            final result = await repo.versions();
            if (context.mounted) await _showJson(context, '组件版本', result);
          }),
        ),
        PreviewRow(
          label: '查看公告',
          onTap: () => run(() async {
            final result = await repo.notice();
            if (context.mounted)
              await openChatDocument(
                context,
                '公告',
                managementText(result['content']) ?? '暂无公告。',
              );
          }),
        ),
      ],
      open: (context, version, _) async {
        final data = await repo.changelog(version);
        if (context.mounted)
          await openChatDocument(
            context,
            'v$version',
            data['content'] as String? ?? '',
          );
      },
    ),
  );

  static String _status(Object? value) => switch (value) {
    'pending' => '等待处理',
    'processing' || 'running' => '处理中',
    'completed' || 'done' || 'success' => '已完成',
    'failed' || 'error' => '失败',
    'idle' => '暂无记录',
    _ => '未知',
  };
}

String _httpUrl(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    throw const FormatException();
  }
  return uri.toString();
}

Future<void> _showJson(BuildContext context, String title, Object? value) =>
    openChatDocument(
      context,
      title,
      const JsonEncoder.withIndent('  ').convert(value),
    );
