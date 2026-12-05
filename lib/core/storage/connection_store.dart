// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/connection_profile.dart';

class DashboardCredential {
  const DashboardCredential({
    required this.username,
    required this.token,
    required this.hostPin,
  });

  final String username;
  final String token;
  final String hostPin;

  static bool validToken(Object? value) =>
      value is String && RegExp(r'^[\x21-\x7e]+$').hasMatch(value);
}

class ConnectionStore {
  ConnectionStore(this.preferences, this.secureStorage);

  static const profileKey = 'connection.profile';
  static const _credentialsPrefix = 'connection.credentials.';
  static const _pinPrefix = 'connection.hostKey.';
  final SharedPreferencesAsync preferences;
  final FlutterSecureStorage secureStorage;
  Future<void> _dashboardStorage = Future<void>.value();

  String _dashboardKey(String instanceId) =>
      'dashboard.session.${base64Url.encode(utf8.encode(instanceId))}';

  String _chatKey(String instanceId) => '${_dashboardKey(instanceId)}.chat-key';

  // Order reads, writes and deletes even when a session is replaced while an
  // operation is pending. Each instance has one active dashboard account.
  Future<T> _withDashboardStorage<T>(Future<T> Function() action) {
    final operation = _dashboardStorage.then((_) => action());
    _dashboardStorage = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<DashboardCredential?> readDashboardCredential(String instanceId) =>
      _withDashboardStorage(() async {
        final key = _dashboardKey(instanceId);
        final raw = await secureStorage.read(key: key);
        if (raw == null) return null;
        try {
          final data = jsonDecode(raw);
          if (data
              case {
                'username': final String username,
                'token': final String token,
                'hostPin': final String hostPin,
              }
              when username.trim().isNotEmpty &&
                  hostPin.isNotEmpty &&
                  DashboardCredential.validToken(token)) {
            return DashboardCredential(
              username: username,
              token: token,
              hostPin: hostPin,
            );
          }
        } on FormatException {
          // Discard a malformed record and let the user sign in again.
        }
        await secureStorage.delete(key: key);
        return null;
      });

  Future<void> saveDashboardCredential(
    String instanceId,
    DashboardCredential credential,
  ) => _withDashboardStorage(
    () => secureStorage.write(
      key: _dashboardKey(instanceId),
      value: jsonEncode({
        'username': credential.username,
        'token': credential.token,
        'hostPin': credential.hostPin,
      }),
    ),
  );

  Future<void> deleteDashboardCredential(String instanceId) =>
      _withDashboardStorage(() async {
        await secureStorage.delete(key: _dashboardKey(instanceId));
        await secureStorage.delete(key: _chatKey(instanceId));
      });

  Future<Uint8List?> chatCacheKey(
    String instanceId,
    bool Function() current, {
    required bool create,
  }) => _withDashboardStorage(() async {
    if (!current()) return null;
    final key = _chatKey(instanceId);
    final stored = await secureStorage.read(key: key);
    if (!current()) return null;
    if (stored != null) {
      final bytes = base64Decode(stored);
      return bytes.length == 32 ? bytes : null;
    }
    if (!create) return null;
    final random = Random.secure();
    final bytes = Uint8List.fromList(
      List.generate(32, (_) => random.nextInt(256)),
    );
    await secureStorage.write(key: key, value: base64Encode(bytes));
    return current() ? bytes : null;
  });

  Future<ConnectionProfile?> readProfile() async {
    final raw = await preferences.getString(profileKey);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return ConnectionProfile.fromJson(data['profile'] as Map<String, dynamic>);
  }

  Future<SshCredentials?> readCredentials() async {
    final raw = await preferences.getString(profileKey);
    if (raw == null) return null;
    final ref =
        (jsonDecode(raw) as Map<String, dynamic>)['credentialsRef'] as String;
    final secret = await secureStorage.read(key: '$_credentialsPrefix$ref');
    if (secret == null) return null;
    final data = jsonDecode(secret) as Map<String, dynamic>;
    return SshCredentials(
      data['secret'] as String,
      passphrase: data['passphrase'] as String?,
    );
  }

  Future<void> save(
    ConnectionProfile profile,
    SshCredentials credentials,
  ) async {
    final raw = await preferences.getString(profileKey);
    final oldRef = raw == null
        ? 'b'
        : (jsonDecode(raw) as Map<String, dynamic>)['credentialsRef'] as String;
    final newRef = oldRef == 'a' ? 'b' : 'a';

    // Write the inactive slot first so a failed metadata write keeps the old login usable.
    await secureStorage.write(
      key: '$_credentialsPrefix$newRef',
      value: jsonEncode({
        'secret': credentials.secret,
        'passphrase': credentials.passphrase,
      }),
    );
    try {
      await preferences.setString(
        profileKey,
        jsonEncode({'profile': profile.toJson(), 'credentialsRef': newRef}),
      );
    } catch (_) {
      await secureStorage.delete(key: '$_credentialsPrefix$newRef');
      rethrow;
    }
    // The new profile is committed. A later save will overwrite a stale slot.
    try {
      await secureStorage.delete(key: '$_credentialsPrefix$oldRef');
    } on Exception {
      // Erasing saved data also deletes both slots.
    }
  }

  Future<void> deleteProfile() async {
    await preferences.remove(profileKey);
    await secureStorage.delete(key: '${_credentialsPrefix}a');
    await secureStorage.delete(key: '${_credentialsPrefix}b');
  }

  Future<String?> readPin(String endpoint) =>
      secureStorage.read(key: '$_pinPrefix$endpoint');

  Future<void> writePin(String endpoint, String pin) =>
      secureStorage.write(key: '$_pinPrefix$endpoint', value: pin);

  Future<void> removePin(String endpoint) =>
      secureStorage.delete(key: '$_pinPrefix$endpoint');

  Future<int?> preferredPort(ConnectionProfile profile) async {
    final raw = await preferences.getString('webui.origin');
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return data['identity'] == profile.instanceId ? data['port'] as int : null;
  }

  Future<void> savePort(ConnectionProfile profile, int port) =>
      preferences.setString(
        'webui.origin',
        jsonEncode({'identity': profile.instanceId, 'port': port}),
      );

  Future<void> forgetPort() => preferences.remove('webui.origin');
}
