// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_settings.dart';
import '../management/managed_catalog.dart';
import '../management/managed_form.dart';
import '../overview/activity_metric.dart';
import 'settings_form.dart';
import 'system_pages.dart';

class _TaskFeedback extends StatelessWidget {
  const _TaskFeedback(this.task);
  final DemoMaintenanceTask task;

  @override
  Widget build(BuildContext context) {
    final status = switch (task.state) {
      DemoTaskState.running => '进行中 ${task.progress}%',
      DemoTaskState.completed => '已完成',
      DemoTaskState.failed => '更新失败：样例下载超时',
      DemoTaskState.canceled => '已取消',
    };
    return ManagedFeedback('${task.kind.label} · ${task.target} · $status');
  }
}

Future<void> openDemoBackups(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(context, title: '备份', builder: (_) => _BackupsPage(store));

class _BackupsPage extends StatelessWidget {
  const _BackupsPage(this.store);
  final DemoSettingsStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final upload = store.task(DemoMaintenanceKind.upload);
      final busy = store.taskBusy;
      return PreviewPage(
        title: '备份',
        sections: [
          PreviewSection(
            rows: [
              PreviewRow(
                label: '创建备份',
                onTap: busy ? null : () => _create(context),
              ),
              PreviewRow(
                label: upload?.state == DemoTaskState.canceled
                    ? '重试上传'
                    : '上传样例备份',
                onTap: busy ? null : () => _chooseUpload(context, upload),
              ),
              if (upload?.state == DemoTaskState.running)
                PreviewRow(label: '取消上传', onTap: store.cancelUpload),
            ],
          ),
          if ([
            DemoMaintenanceKind.backup,
            DemoMaintenanceKind.upload,
            DemoMaintenanceKind.download,
            DemoMaintenanceKind.restore,
          ].any((kind) => store.task(kind) != null))
            PreviewSection(
              title: '任务',
              rows: [
                for (final kind in [
                  DemoMaintenanceKind.backup,
                  DemoMaintenanceKind.upload,
                  DemoMaintenanceKind.download,
                  DemoMaintenanceKind.restore,
                ])
                  if (store.task(kind) case final task?) _TaskFeedback(task),
              ],
            ),
          PreviewSection(
            title: '备份档案',
            rows: [
              if (store.backups.isEmpty) const PreviewRow(label: '暂无备份'),
              for (final backup in store.backups)
                PreviewRow(
                  key: ValueKey(backup.id),
                  label: backup.label,
                  value: '${backup.size} MB',
                  detail:
                      '${activityTime(backup.at, date: true)} ${activityTime(backup.at, date: false)}',
                  onTap: () =>
                      _openBackup(context, store, backup.id, backup.label),
                ),
            ],
          ),
        ],
      );
    },
  );

  Future<void> _chooseUpload(
    BuildContext context,
    DemoMaintenanceTask? upload,
  ) async {
    if (upload?.state == DemoTaskState.canceled) {
      store.uploadBackup(
        invalid: upload?.target == DemoSettingsStore.damagedBackup,
      );
      return;
    }
    final options = {
      if (!store.nameInUse(DemoSettingsStore.uploadedBackup)) false: '完整样例档案',
      if (!store.nameInUse(DemoSettingsStore.damagedBackup)) true: '损坏样例档案',
    };
    if (options.isEmpty) {
      await showManagedResult(context, '样例档案已上传', '可打开列表中的档案查看校验结果。');
      return;
    }
    final invalid = await chatOptions(context, '选择样例备份', options);
    if (invalid != null && context.mounted) {
      store.uploadBackup(invalid: invalid);
    }
  }

  Future<bool> _create(BuildContext context) => openSettingsForm(
    context,
    title: '创建备份',
    action: '创建',
    detail: '备份包含当前预览实例的系统配置。',
    fields: const [SettingsField('backup', '备份名称')],
    submit: (values) {
      final name = values['backup']!.trim();
      if (store.taskBusy) return '请等待当前维护任务完成';
      if (name.isEmpty) return '请输入备份名称';
      if (store.nameInUse(name)) return '备份名称已存在';
      store.createBackup(name);
      return null;
    },
  );
}

Future<void> _openBackup(
  BuildContext context,
  DemoSettingsStore store,
  int id,
  String title,
) => pushPreviewPage(
  context,
  title: title,
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final backup = store.backup(id);
      final download = store.task(DemoMaintenanceKind.download);
      final currentDownload =
          download != null && download.target == backup?.label
          ? download
          : null;
      return PreviewPage(
        title: backup?.label ?? '备份详情',
        sections: [
          PreviewSection(
            rows: [
              if (backup == null)
                const PreviewRow(label: '此档案已移除')
              else ...[
                PreviewRow(label: '档案大小', value: '${backup.size} MB'),
                PreviewRow(label: '实例名称', value: backup.config.label),
                PreviewRow(
                  label: '下载样例',
                  onTap: store.taskBusy ? null : () => store.downloadBackup(id),
                ),
                if (currentDownload != null) _TaskFeedback(currentDownload),
                if (currentDownload?.state == DemoTaskState.completed)
                  PreviewRow(
                    label: '查看下载结果',
                    onTap: () => openChatDocument(
                      context,
                      '样例下载 · ${backup.label}',
                      '${backup.label}.demo\n实例：${backup.config.label}\n日志级别：${backup.config.level}\n工作进程数：${backup.config.workers}\n首启公告：${backup.config.firstNotice ? '开启' : '关闭'}',
                    ),
                  ),
                PreviewRow(
                  label: '重命名备份',
                  onTap: store.taskBusy
                      ? null
                      : () async {
                          final name = await chatText(
                            context,
                            '备份名称',
                            initial: backup.label,
                          );
                          if (name != null &&
                              context.mounted &&
                              !store.renameBackup(id, name)) {
                            await showManagedResult(
                              context,
                              '无法重命名',
                              '请使用不同的备份名称。',
                            );
                          }
                        },
                ),
                PreviewRow(
                  label: '校验与恢复',
                  onTap: () => _openRestore(context, store, id),
                ),
                PreviewRow(
                  label: '删除备份',
                  onTap: store.taskBusy
                      ? null
                      : () async {
                          if (await confirmManagedAction(
                                context,
                                '删除「${backup.label}」？',
                                '此档案将从预览列表移除。',
                                '删除',
                              ) &&
                              context.mounted) {
                            store.removeBackup(id);
                            Navigator.of(context).pop();
                          }
                        },
                ),
              ],
            ],
          ),
        ],
      );
    },
  ),
);

Future<void> _openRestore(
  BuildContext context,
  DemoSettingsStore store,
  int id,
) => pushPreviewPage(
  context,
  title: '校验与恢复',
  builder: (_) => _RestorePage(store, id),
);

class _RestorePage extends StatelessWidget {
  const _RestorePage(this.store, this.id);
  final DemoSettingsStore store;
  final int id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final backup = store.backup(id);
      final current = store.system;
      final archive = backup?.valid == true ? backup?.config : null;
      final task = store.task(DemoMaintenanceKind.restore);
      return PreviewPage(
        title: '校验与恢复',
        sections: [
          PreviewSection(
            rows: [
              PreviewRow(
                label: '校验结果',
                value: backup == null
                    ? '档案不可用'
                    : backup.valid
                    ? '校验通过'
                    : '校验失败',
              ),
              if (backup != null && !backup.valid)
                const ManagedFeedback('样例档案缺少完整索引，请选择通过校验的备份。'),
              if (backup != null)
                PreviewRow(label: '目标备份', detail: backup.label),
              if (task != null && backup?.label == task.target)
                _TaskFeedback(task),
            ],
          ),
          if (archive != null) ...[
            PreviewSection(
              title: '当前配置 → 备份配置',
              rows: [
                PreviewRow(
                  label: '实例名称',
                  detail: '${current.label} → ${archive.label}',
                ),
                PreviewRow(
                  label: '日志级别',
                  detail: '${current.level} → ${archive.level}',
                ),
                PreviewRow(
                  label: '工作进程数',
                  detail: '${current.workers} → ${archive.workers}',
                ),
                PreviewRow(
                  label: '首启公告',
                  detail:
                      '${current.firstNotice ? '开启' : '关闭'} → ${archive.firstNotice ? '开启' : '关闭'}',
                ),
              ],
            ),
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '恢复此备份',
                  onTap: store.taskBusy
                      ? null
                      : () async {
                          if (await confirmManagedAction(
                                context,
                                '恢复「${backup!.label}」？',
                                '将用该档案替换当前预览实例的系统配置。',
                                '恢复',
                              ) &&
                              context.mounted) {
                            store.restoreBackup(id);
                          }
                        },
                ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

Future<void> openDemoUpdates(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(context, title: '更新', builder: (_) => _UpdatesPage(store));

class _UpdatesPage extends StatelessWidget {
  const _UpdatesPage(this.store);
  final DemoSettingsStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => PreviewPage(
      title: '更新',
      sections: [
        PreviewSection(
          rows: [
            PreviewRow(label: '核心版本', value: store.coreVersion),
            PreviewRow(label: '面板版本', value: store.dashboardVersion),
            PreviewRow(label: '检查更新', onTap: () => _check(context)),
            PreviewRow(label: '查看版本记录', onTap: () => openDemoReleases(context)),
          ],
        ),
        for (final (kind, current, available) in [
          (
            DemoMaintenanceKind.core,
            store.coreVersion,
            DemoSettingsStore.coreReleases,
          ),
          (
            DemoMaintenanceKind.dashboard,
            store.dashboardVersion,
            DemoSettingsStore.dashboardReleases,
          ),
        ])
          _updateSection(context, kind, current, available),
        PreviewSection(
          title: 'Python 依赖',
          rows: [
            PreviewRow(
              label: '安装样例依赖',
              onTap: store.taskBusy ? null : () => _installDependency(context),
            ),
            if (store.task(DemoMaintenanceKind.dependency) case final task?)
              _TaskFeedback(task),
            for (final package in store.installed)
              PreviewRow(label: package, value: '已安装'),
          ],
        ),
      ],
    ),
  );

  PreviewSection _updateSection(
    BuildContext context,
    DemoMaintenanceKind kind,
    String current,
    List<String> versions,
  ) {
    final task = store.task(kind);
    return PreviewSection(
      title: kind.label,
      rows: [
        if (task != null) _TaskFeedback(task),
        if (task?.state == DemoTaskState.failed)
          PreviewRow(
            label: '重试更新',
            detail: task!.target,
            onTap: store.taskBusy
                ? null
                : () => store.installUpdate(kind, task.target, retry: true),
          ),
        PreviewRow(
          label: kind == DemoMaintenanceKind.core ? '模拟核心更新' : '模拟面板更新',
          value: current == versions.first ? '已是最新' : versions.first,
          onTap: store.taskBusy || current == versions.first
              ? null
              : () => _chooseUpdate(context, kind, current, versions),
        ),
      ],
    );
  }

  Future<void> _check(BuildContext context) {
    final core = store.coreVersion == DemoSettingsStore.coreReleases.first
        ? '核心已是最新'
        : '核心可更新到 ${DemoSettingsStore.coreReleases.first}';
    final dashboard =
        store.dashboardVersion == DemoSettingsStore.dashboardReleases.first
        ? '面板已是最新'
        : '面板可更新到 ${DemoSettingsStore.dashboardReleases.first}';
    return showManagedResult(context, '样例检查完成', '$core\n$dashboard');
  }

  Future<void> _chooseUpdate(
    BuildContext context,
    DemoMaintenanceKind kind,
    String current,
    List<String> versions,
  ) async {
    final version = await chatOptions(context, '选择样例版本', {
      for (final version in versions)
        if (version.compareTo(current) > 0) version: version,
    });
    if (version == null || !context.mounted) return;
    if (await confirmManagedAction(
          context,
          '${kind.label}到 $version？',
          '完成后将更新预览的版本信息。此流程会在首次下载时演示超时，可从任务状态重试。',
          '开始更新',
        ) &&
        context.mounted) {
      store.installUpdate(kind, version);
    }
  }

  Future<void> _installDependency(BuildContext context) async {
    final package = await chatOptions(context, '选择样例依赖', {
      'httpx': 'httpx',
      'pillow': 'pillow',
    });
    if (package == null || !context.mounted) return;
    if (store.installed.contains(package)) {
      await showManagedResult(context, '已安装', '$package 已在样例依赖列表中。');
      return;
    }
    store.installDependency(package);
  }
}

Future<void> openDemoRestart(
  BuildContext context,
  DemoSettingsStore store,
) => pushPreviewPage(
  context,
  title: '重启与升级恢复',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => PreviewPage(
      title: '重启与升级恢复',
      sections: [
        PreviewSection(
          rows: [
            PreviewRow(label: '连接状态', value: store.connection.label),
            if (store.task(DemoMaintenanceKind.restart) case final task?)
              _TaskFeedback(task),
            PreviewRow(
              label: '重启样例服务',
              detail: store.server?.label,
              onTap: store.taskBusy || !store.connected
                  ? null
                  : () async {
                      if (await confirmManagedAction(
                            context,
                            '重启「${store.server!.label}」？',
                            '预览连接会短暂断开，完成后自动恢复。',
                            '重启',
                          ) &&
                          context.mounted) {
                        store.restart();
                      }
                    },
            ),
          ],
        ),
        PreviewSection(
          title: '升级恢复',
          rows: [
            PreviewRow(
              label: '使用恢复令牌',
              detail: store.recoveryPending ? '核心样例已更新，可进入升级恢复。' : '当前没有待恢复的升级',
              onTap:
                  !store.recoveryPending ||
                      store.taskBusy ||
                      store.server == null
                  ? null
                  : () => openSettingsForm(
                      context,
                      title: '升级恢复',
                      action: '恢复',
                      detail:
                          '目标为 ${store.server!.label}。使用样例令牌 ${DemoSettingsStore.recoveryToken} 恢复并重启。',
                      fields: const [SettingsField('token', '样例恢复令牌')],
                      submit: (values) =>
                          store.recoverUpgrade(values['token']!),
                    ),
            ),
          ],
        ),
      ],
    ),
  ),
);
