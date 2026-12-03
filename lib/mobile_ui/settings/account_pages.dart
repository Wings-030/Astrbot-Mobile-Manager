// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../components/preview_page.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_account.dart';
import '../demo/demo_settings.dart';
import '../management/managed_catalog.dart';
import '../management/managed_form.dart';
import 'settings_form.dart';

const demoNotice =
    '欢迎试用 AstrBot Mobile。设置中的连接、账号和维护操作使用本地样例。'
    '可以先完成样例登录，再体验双重验证、备份和更新。';

Future<void> showDemoNotice(
  BuildContext context,
  DemoSettingsStore store,
) async {
  await showManagedResult(context, '首启公告', demoNotice);
  if (context.mounted) store.acknowledgeNotice();
}

Future<void> openDemoAccount(BuildContext context, DemoSettingsStore store) =>
    pushPreviewPage(context, title: '账号', builder: (_) => _AccountPage(store));

class _AccountPage extends StatelessWidget {
  const _AccountPage(this.store);
  final DemoSettingsStore store;
  DemoAccount get account => store.account;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      return PreviewPage(
        title: '账号',
        sections: [
          switch (account.stage) {
            DemoSignIn.setup => PreviewSection(
              rows: [
                const PreviewRow(label: '状态', value: '未初始化'),
                PreviewRow(label: '初始化样例账号', onTap: () => _setup(context)),
              ],
            ),
            DemoSignIn.password => PreviewSection(
              rows: [
                PreviewRow(label: '样例账号', value: account.username),
                PreviewRow(label: '登录', onTap: () => _login(context)),
              ],
            ),
            DemoSignIn.verification => PreviewSection(
              rows: [
                const ManagedFeedback('密码已通过，请完成双重验证。'),
                PreviewRow(label: '输入验证码', onTap: () => _verify(context)),
                PreviewRow(label: '使用恢复码', onTap: () => _recover(context)),
                PreviewRow(label: '取消登录', onTap: account.signOut),
              ],
            ),
            DemoSignIn.signedIn => PreviewSection(
              rows: [
                PreviewRow(label: '已登录', value: account.username),
                PreviewRow(label: '编辑账号', onTap: () => _edit(context)),
                PreviewRow(
                  label: '双重验证',
                  value: account.totpEnabled ? '已启用' : '未启用',
                  onTap: () => _openTotp(context, account),
                ),
                PreviewRow(
                  label: 'API 密钥',
                  value:
                      '${account.keys.where((key) => !key.revoked).length} 个有效',
                  onTap: () => _openKeys(context, account),
                ),
                PreviewRow(
                  label: '退出登录',
                  onTap: () async {
                    if (await confirmManagedAction(
                          context,
                          '退出样例账号？',
                          '再次进入账号安全设置需要重新登录。',
                          '退出',
                        ) &&
                        context.mounted) {
                      account.signOut();
                    }
                  },
                ),
              ],
            ),
          },
        ],
      );
    },
  );

  Future<void> _setup(BuildContext context) async {
    final initialized = await openSettingsForm(
      context,
      title: '初始化账号',
      action: '初始化',
      detail: '使用虚构资料。示例密码为 ${DemoAccount.samplePassword}。',
      fields: const [
        SettingsField('user', '样例账号', initial: DemoAccount.sampleUser),
        SettingsField('password', '样例密码', secret: true),
      ],
      submit: (values) => account.setup(values['user']!, values['password']!),
    );
    if (initialized &&
        context.mounted &&
        store.system.firstNotice &&
        !store.noticeRead) {
      await showDemoNotice(context, store);
    }
  }

  Future<void> _login(BuildContext context) async {
    final done = await openSettingsForm(
      context,
      title: '登录样例账号',
      action: '登录',
      fields: [
        SettingsField('user', '样例账号', initial: account.username ?? ''),
        const SettingsField('password', '样例密码', secret: true),
      ],
      submit: (values) => account.signIn(values['user']!, values['password']!),
    );
    if (done && context.mounted && account.stage == DemoSignIn.verification) {
      await _verify(context);
    }
  }

  Future<bool> _verify(BuildContext context) => openSettingsForm(
    context,
    title: '登录验证',
    action: '验证',
    detail: '输入样例验证码 ${DemoAccount.verificationCode}，也可返回使用恢复码。',
    fields: const [SettingsField('code', '验证码', numeric: true)],
    submit: (values) => account.verify(values['code']!),
  );

  Future<bool> _recover(BuildContext context) => openSettingsForm(
    context,
    title: '使用恢复码',
    action: '验证',
    detail: '每个样例恢复码可使用一次。',
    fields: const [SettingsField('recovery', '恢复码')],
    submit: (values) => account.recover(values['recovery']!),
  );

  Future<bool> _edit(BuildContext context) => openSettingsForm(
    context,
    title: '编辑样例账号',
    confirmChanges: true,
    fields: [
      SettingsField('user', '样例账号', initial: account.username ?? ''),
      const SettingsField('current', '当前密码', secret: true),
      const SettingsField('replacement', '新密码（可选）', secret: true),
    ],
    submit: (values) => account.updateIdentity(
      values['user']!,
      values['current']!,
      values['replacement']!,
    ),
  );
}

Future<void> _openTotp(BuildContext context, DemoAccount account) =>
    pushPreviewPage(
      context,
      title: '双重验证',
      builder: (_) => ListenableBuilder(
        listenable: account,
        builder: (context, _) => PreviewPage(
          title: '双重验证',
          sections: [
            if (!account.signedIn)
              const PreviewSection(rows: [PreviewRow(label: '请先登录样例账号')])
            else if (!account.totpEnabled)
              PreviewSection(
                rows: [
                  const PreviewRow(label: '状态', value: '未启用'),
                  const PreviewRow(
                    label: '认证器样例',
                    detail: DemoAccount.setupSeed,
                    leading: Icon(CupertinoIcons.qrcode),
                  ),
                  PreviewRow(
                    label: '验证并启用',
                    onTap: () async {
                      final enabled = await openSettingsForm(
                        context,
                        title: '启用双重验证',
                        action: '启用',
                        detail: '样例验证码为 ${DemoAccount.verificationCode}。',
                        fields: const [
                          SettingsField('code', '验证码', numeric: true),
                        ],
                        submit: (values) => account.enableTotp(values['code']!),
                      );
                      if (enabled && context.mounted) {
                        await _openRecoveryCodes(context, account);
                      }
                    },
                  ),
                ],
              )
            else
              PreviewSection(
                rows: [
                  const PreviewRow(label: '状态', value: '已启用'),
                  PreviewRow(
                    label: '恢复码',
                    value: '剩余 ${account.recoveryCodes.length} 个',
                    onTap: () => _openRecoveryCodes(context, account),
                  ),
                  PreviewRow(
                    label: '停用双重验证',
                    onTap: () => openSettingsForm(
                      context,
                      title: '停用双重验证',
                      action: '停用',
                      detail: '停用后，已签发的样例恢复码会失效。',
                      fields: const [
                        SettingsField('password', '当前密码', secret: true),
                      ],
                      submit: (values) =>
                          account.disableTotp(values['password']!),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );

Future<void> _openRecoveryCodes(BuildContext context, DemoAccount account) =>
    pushPreviewPage(
      context,
      title: '恢复码',
      builder: (_) => ListenableBuilder(
        listenable: account,
        builder: (context, _) => PreviewPage(
          title: '恢复码',
          sections: [
            PreviewSection(
              rows: [
                if (!account.signedIn || !account.totpEnabled)
                  const PreviewRow(label: '当前没有可用的样例恢复码')
                else ...[
                  for (final code in account.recoveryCodes)
                    PreviewRow(label: code),
                  if (account.recoveryCodes.isEmpty)
                    const PreviewRow(label: '恢复码已用完'),
                  PreviewRow(
                    label: '生成新恢复码',
                    onTap: () async {
                      if (await confirmManagedAction(
                            context,
                            '重新生成恢复码？',
                            '现有恢复码将立即失效。',
                            '生成',
                          ) &&
                          context.mounted) {
                        account.renewRecoveryCodes();
                      }
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );

Future<void> _openKeys(
  BuildContext context,
  DemoAccount account,
) => pushPreviewPage(
  context,
  title: 'API 密钥',
  builder: (_) => ListenableBuilder(
    listenable: account,
    builder: (context, _) => PreviewPage(
      title: 'API 密钥',
      sections: [
        PreviewSection(
          rows: [
            if (!account.signedIn)
              const PreviewRow(label: '请先登录样例账号')
            else ...[
              PreviewRow(
                label: '签发样例密钥',
                onTap: () async {
                  final name = await chatText(context, '密钥名称');
                  if (!context.mounted || name == null) return;
                  final key = account.issueKey(name);
                  if (key == null) {
                    await showManagedResult(context, '无法签发', '请使用不同的样例密钥名称。');
                  } else {
                    await _openKey(context, account, key.id, key.label);
                  }
                },
              ),
              if (account.keys.isEmpty) const PreviewRow(label: '暂无 API 密钥'),
              for (final key in account.keys)
                PreviewRow(
                  label: key.label,
                  value: key.revoked ? '已失效' : '有效',
                  onTap: () => _openKey(context, account, key.id, key.label),
                ),
            ],
          ],
        ),
      ],
    ),
  ),
);

Future<void> _openKey(
  BuildContext context,
  DemoAccount account,
  int id,
  String title,
) => pushPreviewPage(
  context,
  title: title,
  builder: (_) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      final key = account.signedIn ? account.key(id) : null;
      return PreviewPage(
        title: key?.label ?? 'API 密钥',
        sections: [
          PreviewSection(
            rows: [
              if (key == null)
                const PreviewRow(label: '密钥不可用')
              else ...[
                PreviewRow(label: '状态', value: key.revoked ? '已失效' : '有效'),
                if (!key.revoked) ...[
                  PreviewRow(label: '样例密钥', detail: key.value),
                  PreviewRow(
                    label: '复制样例密钥',
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: key.value));
                      if (context.mounted) {
                        await showManagedResult(context, '已复制', '样例密钥已放入剪贴板。');
                      }
                    },
                  ),
                  PreviewRow(
                    label: '吊销密钥',
                    onTap: () async {
                      if (await confirmManagedAction(
                            context,
                            '吊销「${key.label}」？',
                            '该样例密钥将立即失效。',
                            '吊销',
                          ) &&
                          context.mounted) {
                        account.revokeKey(id);
                      }
                    },
                  ),
                ],
                PreviewRow(
                  label: '删除密钥',
                  onTap: () async {
                    if (await confirmManagedAction(
                          context,
                          '删除「${key.label}」？',
                          '该记录将从密钥列表移除。',
                          '删除',
                        ) &&
                        context.mounted) {
                      account.removeKey(id);
                      if (account.key(id) == null) Navigator.of(context).pop();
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
