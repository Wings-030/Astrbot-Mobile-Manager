// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../data/management/live_account_repository.dart';
import '../../data/management/live_core_management_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../management/live_admin_widgets.dart';
import '../management/live_core_management_page.dart' show adminId, adminTitle;

Future<void> openLiveAccount(
  BuildContext context,
  DashboardSession session,
) => openAdminActions(
  context,
  '账号',
  (context, run, _) => [
    PreviewRow(label: '面板账号', value: session.username ?? '未登录'),
    PreviewRow(
      label: '修改用户名或密码',
      onTap: () => run(() async {
        final repo = LiveAccountRepository(session.scopedSdk());
        final action = await chatOptions(context, '账号修改', {
          'name': '修改用户名',
          'password': '修改密码',
        });
        if (action == null || !context.mounted) return;
        final old = await adminInput<String>(context, '当前密码', secret: true);
        if (old == null || old.isEmpty || !context.mounted) return;
        String? name;
        String? password;
        if (action == 'name') {
          name = await chatText(context, '新用户名');
          if (name == null || !context.mounted) return;
        } else {
          password = await adminInput<String>(context, '新密码', secret: true);
          if (password == null || password.isEmpty || !context.mounted) return;
          final confirm = await adminInput<String>(
            context,
            '再次输入新密码',
            secret: true,
          );
          if (confirm == null || !context.mounted) return;
          if (confirm != password) {
            await dashboardMessage(context, '两次输入的新密码不一致。');
            return;
          }
        }
        if (!await confirmChatDelete(
              context,
              '保存账号修改？',
              '保存后需要重新登录。',
              confirmLabel: '保存',
            ) ||
            !context.mounted)
          return;
        await repo.updateAccount(old, username: name, nextPassword: password);
        await session.signOut();
      }),
    ),
    PreviewRow(
      label: '双因素认证',
      onTap: () =>
          run(() => _totp(context, LiveAccountRepository(session.scopedSdk()))),
    ),
    PreviewRow(
      label: '开发者 API Key',
      onTap: () =>
          run(() => _keys(context, LiveAccountRepository(session.scopedSdk()))),
    ),
    PreviewRow(label: '退出登录', onTap: () => run(session.signOutFromSettings)),
  ],
);

Future<String?> _code(BuildContext context, String prompt) =>
    adminInput<String>(
      context,
      prompt,
      secret: true,
      parse: (input) {
        final value = input.trim();
        if (!RegExp(r'^\d{6}$').hasMatch(value)) throw const FormatException();
        return value;
      },
    );

Future<void> _totp(BuildContext context, LiveAccountRepository repo) async {
  var enabled = repo.totp(await repo.system())['enable'] == true;
  if (!context.mounted) return;
  await openAdminActions(
    context,
    '双因素认证',
    (context, run, redraw) => [
      PreviewRow(label: '验证器', value: enabled ? '已启用' : '未启用'),
      PreviewRow(
        label: enabled ? '更换验证器密钥' : '启用双因素认证',
        onTap: () => run(() async {
          final original = await repo.system();
          if (!context.mounted) return;
          final wasEnabled = repo.totp(original)['enable'] == true;
          final oldCode = wasEnabled ? await _code(context, '当前验证器验证码') : null;
          if (wasEnabled && oldCode == null || !context.mounted) return;
          final start = await repo.setupTotp(code: oldCode);
          if (!context.mounted) return;
          final secret = adminId(start, 'secret');
          await openChatDocument(context, '在验证器中手动添加时间型密钥', secret);
          if (!context.mounted) return;
          final code = await _code(context, '新验证器的验证码');
          if (code == null || !context.mounted) return;
          final recovery = await repo.setupTotp(code: code, secret: secret);
          if (!context.mounted) return;
          final authorization = wasEnabled
              ? await _code(context, '用于保存的下一组动态验证码')
              : null;
          if (wasEnabled && authorization == null || !context.mounted) return;
          final current = await repo.system();
          requireSameConfig(repo.totp(original), repo.totp(current));
          await repo.saveTotp(current, {
            'enable': true,
            'secret': secret,
            'recovery_code_hash': adminId(recovery, 'recovery_code_hash'),
          }, code: authorization);
          enabled = true;
          redraw();
          if (context.mounted)
            await openChatDocument(
              context,
              '请保存新的恢复码',
              adminId(recovery, 'recovery_code'),
            );
        }),
      ),
      if (enabled) ...[
        PreviewRow(
          label: '更换恢复码',
          onTap: () => run(() async {
            final original = await repo.system();
            if (!context.mounted) return;
            final authorization = await _code(context, '当前验证器验证码');
            if (authorization == null || !context.mounted) return;
            final data = await repo.newRecoveryCode();
            final current = await repo.system();
            requireSameConfig(repo.totp(original), repo.totp(current));
            await repo.saveTotp(current, {
              'recovery_code_hash': adminId(data, 'recovery_code_hash'),
            }, code: authorization);
            if (context.mounted)
              await openChatDocument(
                context,
                '请保存新的恢复码',
                adminId(data, 'recovery_code'),
              );
          }),
        ),
        PreviewRow(
          label: '停用双因素认证',
          onTap: () => run(() async {
            if (!await confirmChatDelete(
                  context,
                  '停用双因素认证？',
                  '当前验证器和恢复码将失效。',
                  confirmLabel: '停用',
                ) ||
                !context.mounted)
              return;
            final authorization = await _code(context, '当前验证器验证码');
            if (authorization == null || !context.mounted) return;
            await repo.saveTotp(await repo.system(), {
              'enable': false,
            }, code: authorization);
            enabled = false;
            redraw();
          }),
        ),
      ],
    ],
  );
}

const _scopeLabels = {
  'chat': '会话与对话',
  'data': '会话数据',
  'file': '附件',
  'im': '主动消息',
  'bot': '消息平台',
  'provider': '模型服务',
  'persona': '人格',
  'config': '系统配置（含平台和模型）',
  'plugin': '插件',
  'mcp': 'MCP 服务',
  'skill': 'Skills',
  'chat:admin': '允许使用 AstrBot 管理员身份',
  'config:edit_admin': '允许修改管理员 ID',
};

Future<void> _keys(BuildContext context, LiveAccountRepository repo) =>
    pushPreviewPage(
      context,
      title: '开发者 API Key',
      builder: (_) => LiveAdminCatalog<ConfigMap>(
        title: '开发者 API Key',
        load: repo.keys,
        name: adminTitle,
        detail: (row) => row['is_revoked'] == true
            ? '已吊销'
            : row['is_expired'] == true
            ? '已到期'
            : managementText(row['key_prefix']),
        controls: (context, run, reload) => [
          PreviewRow(
            label: '新建 API Key',
            onTap: () => run(() async {
              final name = await chatText(context, 'Key 名称');
              if (name == null || !context.mounted) return;
              final scopes = await Navigator.of(context).push<List<String>>(
                CupertinoPageRoute(builder: (_) => const _KeyScopes()),
              );
              if (scopes == null || !context.mounted) return;
              final days = await adminInput<String>(
                context,
                '有效天数（留空为长期）',
                parse: (input) {
                  final text = input.trim();
                  if (text.isNotEmpty && (int.tryParse(text) ?? 0) < 1)
                    throw const FormatException();
                  return text;
                },
              );
              if (days == null || !context.mounted) return;
              final created = await repo.createKey(
                name,
                scopes,
                int.tryParse(days),
              );
              reload();
              if (context.mounted) {
                await openChatDocument(
                  context,
                  '请保存 API Key，关闭后无法再次查看',
                  adminId(created, 'api_key'),
                );
              }
            }),
          ),
        ],
        open: (context, row, changed) async {
          final id = adminId(row, 'key_id');
          final name = adminTitle(row);
          final scopes = row['scopes'];
          await openAdminActions(
            context,
            name,
            (context, run, _) => [
              PreviewRow(
                label: '权限',
                detail: scopes is List
                    ? scopes
                          .whereType<String>()
                          .map((scope) => _scopeLabels[scope] ?? scope)
                          .join('、')
                    : null,
              ),
              PreviewRow(
                label: '到期时间',
                detail: managementText(row['expires_at']) ?? '长期有效',
              ),
              if (row['is_revoked'] != true)
                PreviewRow(
                  label: '吊销 Key',
                  onTap: () => run(() async {
                    if (!await confirmChatDelete(
                          context,
                          '吊销 API Key？',
                          name,
                          confirmLabel: '吊销',
                        ) ||
                        !context.mounted)
                      return;
                    await repo.revokeKey(id);
                    changed();
                    if (context.mounted) Navigator.of(context).pop();
                  }),
                ),
              PreviewRow(
                label: '删除 Key',
                onTap: () => run(() async {
                  if (!await confirmChatDelete(context, '删除 API Key？', name) ||
                      !context.mounted)
                    return;
                  await repo.deleteKey(id);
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

class _KeyScopes extends StatefulWidget {
  const _KeyScopes();
  @override
  State<_KeyScopes> createState() => _KeyScopesState();
}

class _KeyScopesState extends State<_KeyScopes> {
  final scopes = <String>{};

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '选择 API 权限',
    trailing: CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: scopes.isEmpty
          ? null
          : () => Navigator.of(context).pop(scopes.toList()),
      child: const Text('继续'),
    ),
    sections: [
      PreviewSection(
        rows: [
          for (final scope in _scopeLabels.entries)
            PreviewRow(
              label: scope.value,
              selected: scopes.contains(scope.key),
              onTap: () => setState(() {
                if (scopes.remove(scope.key)) {
                  if (scope.key == 'chat') scopes.remove('chat:admin');
                  if (scope.key == 'config') scopes.remove('config:edit_admin');
                } else {
                  scopes.add(scope.key);
                  if (scope.key == 'chat:admin') scopes.add('chat');
                  if (scope.key == 'config:edit_admin') scopes.add('config');
                }
              }),
            ),
        ],
      ),
    ],
  );
}
