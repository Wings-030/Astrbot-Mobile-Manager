// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

enum Authentication { password, privateKey }

enum ConnectionMethod {
  ssh('SSH'),
  https('HTTPS'),
  localHttp('局域网 / 组网 HTTP');

  const ConnectionMethod(this.label);
  final String label;
}

class ConnectionProfile {
  const ConnectionProfile({
    required this.host,
    required this.username,
    this.id,
    this.name = '',
    this.sshPort = 22,
    this.authentication = Authentication.password,
    this.dashboardHost = '127.0.0.1',
    this.dashboardPort = 6185,
  }) : method = ConnectionMethod.ssh,
       address = null,
       certificateFingerprint = null;

  const ConnectionProfile.direct({
    required this.method,
    required Uri address,
    this.id,
    this.name = '',
    this.certificateFingerprint,
  }) : address = address,
       host = '',
       username = '',
       sshPort = 22,
       authentication = Authentication.password,
       dashboardHost = '',
       dashboardPort = 6185;

  factory ConnectionProfile.fromJson(Map<String, dynamic> json) {
    final method = ConnectionMethod.values.byName(
      json['method'] as String? ?? 'ssh',
    );
    final id = json['id'] as String?;
    final name = json['name'] as String? ?? '';
    if (method != ConnectionMethod.ssh) {
      return ConnectionProfile.direct(
        method: method,
        address: parseDashboardAddress(method, json['address'] as String),
        id: id,
        name: name,
        certificateFingerprint: method == ConnectionMethod.https
            ? parseCertificateFingerprint(
                json['certificateFingerprint'] as String? ?? '',
              )
            : null,
      );
    }
    return ConnectionProfile(
      id: id,
      name: name,
      host: json['host'] as String,
      username: json['username'] as String,
      sshPort: json['sshPort'] as int,
      authentication: Authentication.values.byName(
        json['authentication'] as String,
      ),
      dashboardHost: json['dashboardHost'] as String,
      dashboardPort: json['dashboardPort'] as int,
    );
  }

  final String? id;
  final String name;
  final ConnectionMethod method;
  final Uri? address;
  final String? certificateFingerprint;
  final String host;
  final String username;
  final int sshPort;
  final Authentication authentication;
  final String dashboardHost;
  final int dashboardPort;

  bool get usesSsh => method == ConnectionMethod.ssh;
  bool get canOpenWebUi =>
      usesSsh ||
      method == ConnectionMethod.https && certificateFingerprint == null;
  String get endpointLabel => usesSsh ? sshEndpoint : address.toString();
  String get displayName => name.isNotEmpty
      ? name
      : usesSsh
      ? host
      : address!.host;

  String get sshEndpoint =>
      Uri(scheme: 'ssh', host: host.toLowerCase(), port: sshPort).toString();

  // Keep the original instance ID and pin key for the migrated SSH profile.
  String get sshPinKey => id == null ? sshEndpoint : 'profile:$id';
  String? get directTrust => address == null
      ? null
      : 'direct:${address!.origin}:${certificateFingerprint ?? method.name}';

  String get serverIdentity =>
      directTrust ??
      [
        sshEndpoint,
        username,
        dashboardHost.toLowerCase(),
        dashboardPort,
      ].join('\n');

  String get instanceId => id ?? serverIdentity;

  Map<String, Object> toJson() => {
    if (id != null) 'id': id!,
    'name': name,
    'method': method.name,
    if (usesSsh) ...{
      'host': host,
      'username': username,
      'sshPort': sshPort,
      'authentication': authentication.name,
      'dashboardHost': dashboardHost,
      'dashboardPort': dashboardPort,
    } else ...{
      'address': address.toString(),
      if (certificateFingerprint != null)
        'certificateFingerprint': certificateFingerprint!,
    },
  };
}

Uri parseDashboardAddress(ConnectionMethod method, String input) {
  final uri = Uri.tryParse(input.trim());
  final scheme = method == ConnectionMethod.https ? 'https' : 'http';
  if (method == ConnectionMethod.ssh ||
      uri == null ||
      uri.scheme != scheme ||
      uri.host.isEmpty ||
      uri.authority.contains('@') ||
      uri.host.contains('%') ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path != '' && uri.path != '/') ||
      uri.port < 1 ||
      uri.port > 65535) {
    throw FormatException('请输入 $scheme://主机[:端口]，仅填写服务器根地址。');
  }
  if (method == ConnectionMethod.localHttp && !_controlledAddress(uri.host)) {
    throw const FormatException('HTTP 仅接受局域网或虚拟组网的私有 IP 地址。');
  }
  return uri.replace(path: '/');
}

bool _controlledAddress(String host) {
  final address = InternetAddress.tryParse(host);
  if (address == null) return false;
  final bytes = address.rawAddress;
  if (address.type == InternetAddressType.IPv6)
    return (bytes[0] & 0xfe) == 0xfc;
  return bytes[0] == 10 ||
      bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31 ||
      bytes[0] == 192 && bytes[1] == 168 ||
      bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127;
}

String? parseCertificateFingerprint(String input) {
  final fingerprint = input.trim().toLowerCase().replaceAll(':', '');
  if (fingerprint.isEmpty && input.trim().isEmpty) return null;
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint)) {
    throw const FormatException('请输入 64 位十六进制的 SHA-256 证书指纹。');
  }
  return fingerprint;
}

class SshCredentials {
  const SshCredentials(this.secret, {this.passphrase});

  /// SSH password or PEM/OpenSSH private key, depending on the profile.
  final String secret;
  final String? passphrase;
}
