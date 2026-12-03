// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_settings.dart';
import '../management/managed_catalog.dart';
import '../management/managed_form.dart';
import 'settings_form.dart';

Future<void> openDemoServer(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(
      context,
      title: '服务器连接',
      builder: (_) => _ServerPage(store),
    );

class _ServerPage extends StatelessWidget {
  const _ServerPage(this.store);
  final DemoSettingsStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final server = store.server;
      final step = store.connection;
      final restarting = step == DemoConnectionStep.restarting;
      return PreviewPage(
        title: '服务器连接',
        sections: [
          PreviewSection(
            rows: [
              if (server == null)
                const PreviewRow(label: '尚未保存样例服务器')
              else ...[
                PreviewRow(
                  label: server.label,
                  detail: '${server.user}@${server.host}:${server.port}',
                  value: server.authentication,
                ),
                ManagedFeedback(step.label),
              ],
              PreviewRow(
                label: server == null ? '新建连接配置' : '编辑连接配置',
                onTap: restarting ? null : () => _edit(context),
              ),
            ],
          ),
          if (server != null && step == DemoConnectionStep.fingerprint)
            PreviewSection(
              title: '主机指纹',
              rows: [
                PreviewRow(
                  label: '${server.host}:${server.port}',
                  detail: store.fingerprint,
                ),
                PreviewRow(
                  label: '信任并连接',
                  onTap: () => store.confirmFingerprint(true),
                ),
                PreviewRow(
                  label: '拒绝指纹',
                  onTap: () => store.confirmFingerprint(false),
                ),
              ],
            ),
          if (server != null)
            PreviewSection(
              rows: [
                if (step == DemoConnectionStep.failed ||
                    step == DemoConnectionStep.rejected)
                  PreviewRow(label: '重试连接', onTap: store.testConnection)
                else
                  PreviewRow(
                    label: '测试并连接',
                    onTap: store.connectionBusy ? null : () => _test(context),
                  ),
                if (store.connected || step == DemoConnectionStep.verifying)
                  PreviewRow(
                    label: store.connected ? '断开样例连接' : '取消连接测试',
                    onTap: store.disconnect,
                  ),
                PreviewRow(
                  label: '忘记样例指纹',
                  onTap: restarting
                      ? null
                      : () async {
                          if (await confirmManagedAction(
                                context,
                                '忘记此主机指纹？',
                                '样例连接将断开，下次连接会重新确认主机指纹。',
                                '忘记',
                              ) &&
                              context.mounted) {
                            store.forgetFingerprint();
                          }
                        },
                ),
                PreviewRow(
                  label: '清除样例配置',
                  onTap: restarting
                      ? null
                      : () async {
                          if (await confirmManagedAction(
                                context,
                                '清除「${server.label}」？',
                                '将断开连接，清除预览中的主机和已信任指纹。',
                                '清除',
                              ) &&
                              context.mounted) {
                            store.clearServer();
                          }
                        },
                ),
              ],
            ),
        ],
      );
    },
  );

  Future<void> _test(BuildContext context) async {
    final timeout = await chatOptions(context, '连接测试样例', {
      false: '模拟连接验证',
      true: '模拟连接超时',
    });
    if (timeout != null && context.mounted) {
      store.testConnection(simulateTimeout: timeout);
    }
  }

  Future<bool> _edit(BuildContext context) {
    final server = store.server ?? DemoSettingsStore.defaultServer;
    return openSettingsForm(
      context,
      title: '服务器配置',
      confirmChanges: true,
      detail: '使用内置样例地址，连接与指纹验证均在预览中模拟。',
      fields: [
        SettingsField('label', '显示名称', initial: server.label),
        SettingsField('host', '主机地址', initial: server.host),
        SettingsField(
          'port',
          'SSH 端口',
          initial: server.port.toString(),
          numeric: true,
        ),
        SettingsField('user', 'SSH 用户', initial: server.user),
        SettingsField(
          'auth',
          '认证方式',
          initial: server.authentication,
          options: const ['样例密钥', '样例口令'],
        ),
      ],
      submit: (values) {
        if (store.connection == DemoConnectionStep.restarting) return '请等待重启完成';
        final name = values['label']!.trim();
        final host = values['host']!.trim();
        final port = int.tryParse(values['port']!.trim());
        final user = values['user']!.trim();
        if (name.isEmpty || user.isEmpty) return '请输入显示名称和 SSH 用户';
        if (host.isEmpty || RegExp(r'[\s/@]').hasMatch(host)) {
          return '请输入主机名或 IP 地址';
        }
        if (port == null || port < 1 || port > 65535) {
          return 'SSH 端口应为 1 至 65535';
        }
        store.saveServer((
          label: name,
          host: host,
          port: port,
          user: user,
          authentication: values['auth']!,
        ));
        return null;
      },
    );
  }
}
