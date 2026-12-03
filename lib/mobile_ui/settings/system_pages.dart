// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_settings.dart';
import '../demo/demo_store.dart';
import '../management/managed_catalog.dart';
import '../management/managed_form.dart';
import '../management/operation_pages.dart';
import '../overview/activity_metric.dart';
import 'account_pages.dart';
import 'settings_form.dart';

Future<void> openDemoSystem(BuildContext context, DemoStore demo) =>
    pushPreviewPage(
      context,
      title: '系统设置',
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([demo, demo.settings]),
        builder: (context, _) {
          final store = demo.settings;
          final config = store.system;
          return PreviewPage(
            title: '系统设置',
            sections: [
              PreviewSection(
                title: '服务端配置',
                rows: [
                  PreviewRow(label: '实例名称', value: config.label),
                  PreviewRow(label: '日志级别', value: config.level),
                  PreviewRow(label: '工作进程数', value: '${config.workers}'),
                  PreviewRow(
                    label: '显示首启公告',
                    value: config.firstNotice ? '开启' : '关闭',
                  ),
                  PreviewRow(
                    label: '编辑系统配置',
                    onTap: () => _editSystem(context, store),
                  ),
                ],
              ),
              PreviewSection(
                title: '运行时',
                rows: [
                  PreviewRow(label: '核心版本', value: store.coreVersion),
                  PreviewRow(label: '面板版本', value: store.dashboardVersion),
                  PreviewRow(
                    label: '启动时间',
                    detail: _systemTime(demo.snapshot.startedAt),
                  ),
                  PreviewRow(
                    label: '网络与镜像',
                    onTap: () => _openNetwork(context, store),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

Future<bool> _editSystem(BuildContext context, DemoSettingsStore store) {
  final config = store.system;
  return openSettingsForm(
    context,
    title: '编辑系统配置',
    confirmChanges: true,
    fields: [
      SettingsField('label', '实例名称', initial: config.label),
      SettingsField(
        'level',
        '日志级别',
        initial: config.level,
        options: const ['DEBUG', 'INFO', 'WARN', 'ERROR'],
      ),
      SettingsField(
        'workers',
        '工作进程数',
        initial: '${config.workers}',
        numeric: true,
      ),
      SettingsField(
        'notice',
        '显示首启公告',
        initial: config.firstNotice.toString(),
        toggle: true,
      ),
    ],
    submit: (values) {
      final label = values['label']!.trim();
      final workers = int.tryParse(values['workers']!.trim());
      if (label.isEmpty) return '请输入实例名称';
      if (workers == null || workers < 1 || workers > 16) {
        return '工作进程数应为 1 至 16';
      }
      store.saveSystem((
        label: label,
        level: values['level']!,
        workers: workers,
        firstNotice: values['notice'] == 'true',
      ));
      return null;
    },
  );
}

Future<void> _openNetwork(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(
      context,
      title: '网络与镜像',
      builder: (_) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => PreviewPage(
          title: '网络与镜像',
          sections: [
            _networkSection(context, store, mirror: true),
            _networkSection(context, store, mirror: false),
          ],
        ),
      ),
    );

PreviewSection _networkSection(
  BuildContext context,
  DemoSettingsStore store, {
  required bool mirror,
}) {
  final title = mirror ? 'PyPI 镜像' : 'GitHub 代理';
  final current = mirror ? store.network.mirror : store.network.proxy;
  final options = mirror
      ? DemoSettingsStore.mirrorOptions
      : DemoSettingsStore.proxyOptions;
  final result = mirror ? store.mirrorResult : store.proxyResult;
  return PreviewSection(
    title: title,
    rows: [
      PreviewRow(
        label: '当前来源',
        value: current,
        onTap: () async {
          final value = await chatOptions(context, title, {
            for (final name in options) name: name,
          });
          if (value != null && context.mounted) {
            store.chooseNetwork(
              mirror: mirror ? value : null,
              proxy: mirror ? null : value,
            );
          }
        },
      ),
      PreviewRow(
        label: '测试连接',
        onTap: () => store.probeNetwork(mirror: mirror, speed: false),
      ),
      PreviewRow(
        label: '测速',
        onTap: () => store.probeNetwork(mirror: mirror, speed: true),
      ),
      if (result != null) ManagedFeedback(result),
    ],
  );
}

Future<void> openDemoStorage(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(
      context,
      title: '存储',
      builder: (_) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => PreviewPage(
          title: '存储',
          sections: [
            PreviewSection(
              title: '样例占用',
              rows: [
                for (final area in DemoStorageArea.values)
                  PreviewRow(
                    label: area.label,
                    value: '${store.storageSize(area)} MB',
                  ),
              ],
            ),
            PreviewSection(
              rows: [
                for (final area in [
                  DemoStorageArea.logs,
                  DemoStorageArea.cache,
                ])
                  PreviewRow(
                    label: '清理${area.label}',
                    onTap: store.storageSize(area) == 0
                        ? null
                        : () async {
                            if (await confirmManagedAction(
                                  context,
                                  '清理${area.label}？',
                                  '将释放预览中的 ${store.storageSize(area)} MB。',
                                  '清理',
                                ) &&
                                context.mounted) {
                              store.cleanup(area);
                            }
                          },
                  ),
              ],
            ),
          ],
        ),
      ),
    );

Future<void> openDemoDiagnostics(
  BuildContext context,
  DemoStore demo,
) => pushPreviewPage(
  context,
  title: '诊断',
  builder: (_) => ListenableBuilder(
    listenable: Listenable.merge([demo, demo.settings]),
    builder: (context, _) => PreviewPage(
      title: '诊断',
      sections: [
        PreviewSection(
          rows: [
            PreviewRow(label: '样例连接', value: demo.settings.connection.label),
            PreviewRow(
              label: '查看与导出日志',
              onTap: () => openManagedLogs(context, demo),
            ),
            PreviewRow(
              label: '导出诊断摘要',
              onTap: () => openChatDocument(
                context,
                '诊断摘要',
                [
                  'AstrBot Mobile 离线预览',
                  '核心 ${demo.settings.coreVersion} · 面板 ${demo.settings.dashboardVersion}',
                  '样例状态 ${demo.settings.connection.label}',
                  '启动时间 ${_systemTime(demo.snapshot.startedAt)}',
                  '日志记录 ${demo.management.logs.length} 条',
                ].join('\n'),
              ),
            ),
          ],
        ),
      ],
    ),
  ),
);

Future<void> openDemoAbout(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(
      context,
      title: '关于',
      builder: (_) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => PreviewPage(
          title: '关于',
          sections: [
            PreviewSection(
              rows: [
                const PreviewRow(label: 'AstrBot Mobile', value: '0.1.0'),
                PreviewRow(label: '核心版本', value: store.coreVersion),
                PreviewRow(label: '面板版本', value: store.dashboardVersion),
                PreviewRow(
                  label: '首启公告',
                  onTap: () => showDemoNotice(context, store),
                ),
                PreviewRow(
                  label: '版本记录',
                  onTap: () => openDemoReleases(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );

Future<void> openDemoReleases(BuildContext context) => pushPreviewPage(
  context,
  title: '版本记录',
  builder: (context) => PreviewPage(
    title: '版本记录',
    sections: [
      for (final (label, versions) in [
        ('核心', DemoSettingsStore.coreReleases),
        ('面板', DemoSettingsStore.dashboardReleases),
      ])
        PreviewSection(
          title: label,
          rows: [
            for (final version in versions)
              PreviewRow(
                label: version,
                onTap: () => openDemoReleaseNotes(context, label, version),
              ),
          ],
        ),
    ],
  ),
);

Future<void> openDemoReleaseNotes(
  BuildContext context,
  String label,
  String version,
) => openChatDocument(context, '$label $version', switch ((label, version)) {
  ('核心', '4.23.1') => '本次样例更新改善了任务重试，以及更新后恢复连接的提示。',
  ('核心', _) => '本次样例更新加入了配置备份与运行时状态。',
  ('面板', '4.23.1') => '本次样例更新改善了维护任务的进度和错误提示。',
  _ => '本次样例更新加入了版本历史与诊断摘要。',
});

String _systemTime(DateTime time) =>
    '${activityTime(time, date: true)} ${activityTime(time, date: false)}';
