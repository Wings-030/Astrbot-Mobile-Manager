// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../../mobile_ui/components/preview_page.dart';
import '../../mobile_ui/components/preview_style.dart';
import '../../mobile_ui/conversations/chat_controls.dart';
import '../../models/connection_profile.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({
    super.key,
    this.profile,
    this.credentials,
    this.trailing,
    this.connectOnSave = true,
    required this.onSave,
  });

  final ConnectionProfile? profile;
  final SshCredentials? credentials;
  final Widget? trailing;
  final bool connectOnSave;
  final Future<void> Function(ConnectionProfile, SshCredentials?) onSave;

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  static const _maxKeyBytes = 128 * 1024;
  late ConnectionMethod _channel =
      widget.profile?.method ?? ConnectionMethod.ssh;
  late Authentication _auth =
      widget.profile?.authentication ?? Authentication.password;
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late final _addresses = {
    for (final method in [ConnectionMethod.https, ConnectionMethod.localHttp])
      method: TextEditingController(
        text: widget.profile?.method == method
            ? widget.profile?.address?.toString()
            : null,
      ),
  };
  late final _fingerprint = TextEditingController(
    text: widget.profile?.certificateFingerprint ?? '',
  );
  late final _host = TextEditingController(text: widget.profile?.host ?? '');
  late final _port = TextEditingController(
    text: '${widget.profile?.sshPort ?? 22}',
  );
  late final _username = TextEditingController(
    text: widget.profile?.username ?? '',
  );
  late final _targetHost = TextEditingController(
    text: widget.profile?.usesSsh == true
        ? widget.profile!.dashboardHost
        : '127.0.0.1',
  );
  late final _targetPort = TextEditingController(
    text: '${widget.profile?.dashboardPort ?? 6185}',
  );
  late final _password = TextEditingController(
    text: widget.profile?.authentication == Authentication.password
        ? widget.credentials?.secret
        : null,
  );
  late final _passphrase = TextEditingController(
    text: widget.credentials?.passphrase,
  );
  late String? _privateKey =
      widget.profile?.authentication == Authentication.privateKey
      ? widget.credentials?.secret
      : null;

  String? _keyName;
  String? _error;
  bool _busy = false;
  final _advanced = <ConnectionMethod>{};
  final _scroll = ScrollController();

  @override
  void dispose() {
    for (final field in [
      _name,
      ..._addresses.values,
      _fingerprint,
      _host,
      _port,
      _username,
      _targetHost,
      _targetPort,
      _password,
      _passphrase,
    ]) {
      field.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  String _validatedHost(String value) {
    final host = value.trim();
    if (InternetAddress.tryParse(host) != null) return host;
    final label = RegExp(r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$');
    final name = host.endsWith('.') ? host.substring(0, host.length - 1) : host;
    if (name.length <= 253 && name.split('.').every(label.hasMatch))
      return host;
    throw const FormatException('请输入 IPv4、IPv6 或主机名');
  }

  int _validatedPort(String value) {
    final input = value.trim();
    final port = int.tryParse(input);
    if (port != null &&
        port >= 1 &&
        port <= 65535 &&
        RegExp(r'^[0-9]+$').hasMatch(input)) {
      return port;
    }
    throw const FormatException('请输入 1–65535 之间的端口');
  }

  Future<void> _importKey() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await openFile();
      if (file == null) return;
      if (await file.length() > _maxKeyBytes) throw const FormatException();
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxKeyBytes) throw const FormatException();
      final key = utf8.decode(bytes).trim();
      if (!RegExp(r'^-----BEGIN (OPENSSH|RSA|EC) PRIVATE KEY-----')
          .hasMatch(key)) {
        throw const FormatException();
      }
      if (!mounted) return;
      setState(() {
        _privateKey = key;
        _keyName = file.name;
      });
    } catch (_) {
      _showError('无法导入私钥。请选择 OpenSSH 或 PEM 私钥文件。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  (ConnectionProfile, SshCredentials?) _configuration() {
    final name = _name.text.trim();
    if (_channel != ConnectionMethod.ssh) {
      final address = parseDashboardAddress(
        _channel,
        _addresses[_channel]!.text,
      );
      return (
        ConnectionProfile.direct(
          name: name,
          method: _channel,
          address: address,
          certificateFingerprint: _channel == ConnectionMethod.https
              ? _validateAdvanced(
                  () => parseCertificateFingerprint(_fingerprint.text),
                )
              : null,
        ),
        null,
      );
    }
    final host = _validatedHost(_host.text);
    final username = _username.text.trim();
    if (username.isEmpty) throw const FormatException('请输入 SSH 用户名。');
    final isKey = _auth == Authentication.privateKey;
    final secret = isKey ? _privateKey : _password.text;
    if (secret == null || secret.isEmpty) {
      throw FormatException(isKey ? '请先导入 SSH 私钥。' : '请输入 SSH 密码。');
    }
    return (
      ConnectionProfile(
        name: name,
        host: host,
        sshPort: _validateAdvanced(() => _validatedPort(_port.text)),
        username: username,
        authentication: _auth,
        dashboardHost: _validateAdvanced(
          () => _validatedHost(_targetHost.text),
        ),
        dashboardPort: _validateAdvanced(
          () => _validatedPort(_targetPort.text),
        ),
      ),
      SshCredentials(
        secret,
        passphrase: isKey && _passphrase.text.isNotEmpty
            ? _passphrase.text
            : null,
      ),
    );
  }

  T _validateAdvanced<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      _advanced.add(_channel);
      rethrow;
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final (profile, credentials) = _configuration();
      final previous = widget.profile;
      if (previous?.serverIdentity != profile.serverIdentity) {
        final trust = switch (profile.method) {
          ConnectionMethod.localHttp => '该网络上的其他设备可能读取密码和面板数据。请确认地址和网络由你控制。',
          ConnectionMethod.https when profile.certificateFingerprint != null =>
            '请向管理员核对证书的 SHA-256 指纹。此配置将按该指纹验证服务器证书。',
          _ => null,
        };
        if (previous != null || trust != null) {
          final confirmed = await showCupertinoDialog<bool>(
            context: context,
            builder: (context) => CupertinoAlertDialog(
              title: Text(previous == null ? '确认连接方式' : '更换服务器身份？'),
              content: Text(
                [
                  if (previous != null) '原实例的本机凭据、登录会话、缓存和草稿将被清除。',
                  ?trust,
                ].join('\n\n'),
              ),
              actions: [
                CupertinoDialogAction(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('取消'),
                ),
                CupertinoDialogAction(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('确认保存'),
                ),
              ],
            ),
          );
          if (confirmed != true || !mounted) return;
        }
      }
      await widget.onSave(profile, credentials);
    } on FormatException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('保存失败。请检查设备存储后重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String error) {
    if (!mounted) return;
    setState(() => _error = error);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? placeholder,
    TextInputType keyboard = TextInputType.text,
    bool secret = false,
    TextInputAction action = TextInputAction.next,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(17) > 21;
        final caption = ExcludeSemantics(child: Text(label));
        final input = Semantics(
          label: label,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: PreviewStyle.targetSize),
            child: CupertinoTextField(
              key: ValueKey(label),
              controller: controller,
              enabled: !_busy,
              placeholder: placeholder,
              obscureText: secret,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: !secret,
              keyboardType: keyboard,
              textInputAction: action,
              decoration: null,
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        );
        return stack
            ? Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [caption, input],
                ),
              )
            : Row(
                children: [
                  Expanded(flex: 2, child: caption),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: input),
                ],
              );
      },
    ),
  );

  Widget _advancedToggle() {
    final expanded = _advanced.contains(_channel);
    return PreviewRow(
      label: '高级设置',
      trailing: Icon(
        expanded ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down,
        size: 16,
      ),
      onTap: _busy
          ? null
          : () {
              if (expanded) FocusScope.of(context).unfocus();
              setState(() {
                if (expanded) {
                  _advanced.remove(_channel);
                } else {
                  _advanced.add(_channel);
                }
              });
            },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: DefaultTextStyle(
      style: CupertinoTheme.of(context).textTheme.textStyle,
      child: PreviewPage(
        controller: _scroll,
        title: widget.profile != null
            ? '编辑服务器'
            : widget.connectOnSave
            ? '连接服务器'
            : '添加服务器',
        trailing: _busy ? null : widget.trailing,
        sections: [
          if (_error case final error?)
            PreviewStatusCard(
              status: '请检查配置',
              detail: error,
              color: CupertinoColors.systemRed,
            ),
          PreviewSection(
            rows: [
              _field('显示名称', _name, placeholder: '选填，默认使用主机名'),
              PreviewRow(
                label: '连接方式',
                value: _channel.label,
                onTap: _busy
                    ? null
                    : () async {
                        FocusScope.of(context).unfocus();
                        final choice = await chatOptions(context, '连接方式', {
                          for (final option in ConnectionMethod.values)
                            option: option.label,
                        });
                        if (choice != null && mounted)
                          setState(() {
                            _channel = choice;
                            _error = null;
                          });
                      },
              ),
            ],
          ),
          if (_channel == ConnectionMethod.ssh) ...[
            PreviewSection(
              title: 'SSH 服务器',
              rows: [
                _field(
                  'SSH 主机',
                  _host,
                  placeholder: '主机名或 IP',
                  keyboard: TextInputType.url,
                ),
                _field('SSH 用户名', _username),
                PreviewRow(
                  label: 'SSH 认证方式',
                  value: _auth == Authentication.password ? '密码' : '私钥',
                  onTap: _busy
                      ? null
                      : () async {
                          FocusScope.of(context).unfocus();
                          final choice = await chatOptions(
                            context,
                            'SSH 认证方式',
                            {
                              Authentication.password: '密码',
                              Authentication.privateKey: '私钥',
                            },
                          );
                          if (choice != null && mounted) {
                            setState(() {
                              _auth = choice;
                              _error = null;
                            });
                          }
                        },
                ),
                if (_auth == Authentication.password)
                  _field(
                    'SSH 密码',
                    _password,
                    secret: true,
                    action: TextInputAction.done,
                  )
                else ...[
                  PreviewRow(
                    label: '导入 SSH 私钥',
                    detail:
                        _keyName ??
                        (_privateKey == null ? 'OpenSSH 或 PEM' : '已保存私钥'),
                    onTap: _busy ? null : _importKey,
                  ),
                  _field(
                    '私钥口令',
                    _passphrase,
                    placeholder: '选填',
                    secret: true,
                    action: TextInputAction.done,
                  ),
                ],
              ],
            ),
            PreviewSection(
              rows: [
                _advancedToggle(),
                if (_advanced.contains(_channel)) ...[
                  _field('SSH 端口', _port, keyboard: TextInputType.number),
                  _field('面板主机', _targetHost, keyboard: TextInputType.url),
                  _field(
                    '面板端口',
                    _targetPort,
                    keyboard: TextInputType.number,
                    action: TextInputAction.done,
                  ),
                  const PreviewRow(
                    label: '转发目标',
                    detail: '面板地址从 SSH 服务器访问。127.0.0.1 指 SSH 服务器本机。',
                  ),
                ],
              ],
            ),
          ] else
            PreviewSection(
              title: 'AstrBot 面板',
              rows: [
                _field(
                  '面板地址',
                  _addresses[_channel]!,
                  placeholder: _channel == ConnectionMethod.https
                      ? 'https://bot.example.com'
                      : 'http://192.168.1.10:6185',
                  keyboard: TextInputType.url,
                  action: _advanced.contains(_channel)
                      ? TextInputAction.next
                      : TextInputAction.done,
                ),
                if (_channel == ConnectionMethod.https) _advancedToggle(),
                if (_channel == ConnectionMethod.https &&
                    _advanced.contains(_channel)) ...[
                  _field(
                    'SHA-256 证书指纹',
                    _fingerprint,
                    placeholder: '选填',
                    keyboard: TextInputType.visiblePassword,
                    action: TextInputAction.done,
                  ),
                  const PreviewRow(
                    label: '证书信任',
                    detail: '默认使用系统证书验证。自签名或私有证书可填入已核实的指纹。',
                  ),
                ],
                if (_channel == ConnectionMethod.localHttp)
                  PreviewRow(
                    label: '仅限受控网络',
                    detail: '仅接受私有 IP，包括受支持的虚拟组网地址。密码和面板请求会以明文发送。',
                  ),
              ],
            ),
          CupertinoButton.filled(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const CupertinoActivityIndicator()
                : Text(widget.connectOnSave ? '保存并连接' : '保存'),
          ),
        ],
      ),
    ),
  );
}
