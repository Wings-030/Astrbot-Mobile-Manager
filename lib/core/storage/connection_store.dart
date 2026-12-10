// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/connection_profile.dart';

typedef SavedServers = ({
  List<ConnectionProfile> profiles,
  ConnectionProfile? active,
});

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

  String _homePrefix(String instanceId) => '${_dashboardKey(instanceId)}.home.';

  Future<String?> readDashboardHome(String instanceId, String accountId) =>
      _withDashboardStorage(
        () => preferences.getString('${_homePrefix(instanceId)}$accountId'),
      );

  Future<void> writeDashboardHome(
    String instanceId,
    String accountId,
    String value,
  ) => _withDashboardStorage(
    () => preferences.setString('${_homePrefix(instanceId)}$accountId', value),
  );

  Future<void> _removeDashboardHome(String instanceId) =>
      _withDashboardStorage(() async {
        final prefix = _homePrefix(instanceId);
        final keys = await preferences.getKeys();
        final homeKeys = keys.where((key) => key.startsWith(prefix)).toSet();
        if (homeKeys.isNotEmpty) await preferences.clear(allowList: homeKeys);
      });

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

  static const catalogKey = 'connection.servers';
  Future<void> _catalogStorage = Future<void>.value();

  Future<T> _withCatalog<T>(Future<T> Function() action) {
    final operation = _catalogStorage.then((_) => action());
    _catalogStorage = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<_ServerCatalog> _readCatalog() async {
    final raw = await preferences.getString(catalogKey);
    if (raw != null) return _ServerCatalog.fromJson(jsonDecode(raw));

    final legacy = await preferences.getString(profileKey);
    if (legacy == null) return _ServerCatalog();
    final data = jsonDecode(legacy) as Map<String, dynamic>;
    final server = _SavedServer.fromJson(data);
    final id = server.profile.instanceId;
    final catalog = _ServerCatalog(activeId: id, entries: {id: server});
    // The legacy slot, SSH pin and instance ID still resolve to the same
    // secure storage and database records after the catalog is committed.
    await _writeCatalog(catalog);
    try {
      await preferences.remove(profileKey);
    } on Exception {
      // The catalog is already usable. Foreground cleanup retries the removal.
    }
    return catalog;
  }

  Future<void> _writeCatalog(_ServerCatalog catalog) =>
      preferences.setString(catalogKey, jsonEncode(catalog.toJson()));

  Future<SavedServers> readServers() => _withCatalog(() async {
    final catalog = await _readCatalog();
    return (
      profiles: catalog.entries.values.map((entry) => entry.profile).toList(),
      active: catalog.entries[catalog.activeId]?.profile,
    );
  });

  Future<SshCredentials?> readCredentials(String instanceId) =>
      _withCatalog(() async {
        final catalog = await _readCatalog();
        final ref = catalog.entries[instanceId]?.credentialsRef;
        if (ref == null) return null;
        final secret = await secureStorage.read(key: '$_credentialsPrefix$ref');
        if (secret == null) return null;
        final data = jsonDecode(secret) as Map<String, dynamic>;
        return SshCredentials(
          data['secret'] as String,
          passphrase: data['passphrase'] as String?,
        );
      });

  Future<void> save(
    ConnectionProfile profile,
    SshCredentials? credentials, {
    bool activate = true,
    ConnectionProfile? replacing,
  }) => _withCatalog(() async {
    final catalog = await _readCatalog();
    final id = profile.instanceId;
    if (catalog.retired.containsKey(id)) {
      throw StateError('Server cleanup is pending');
    }
    final previousId = replacing?.instanceId ?? id;
    final previous = catalog.entries[previousId];
    final oldRef = previous?.credentialsRef;
    final newRef = !profile.usesSsh
        ? null
        : credentials == null
        ? (id == previousId ? oldRef : null)
        : _credentialSlot(profile, oldRef);
    if (profile.usesSsh && newRef == null) {
      throw StateError('Missing SSH credentials');
    }
    if (credentials != null && newRef != null && newRef != oldRef) {
      await secureStorage.write(
        key: '$_credentialsPrefix$newRef',
        value: jsonEncode({
          'secret': credentials.secret,
          'passphrase': credentials.passphrase,
        }),
      );
    }
    if (previousId != id && previous != null) {
      catalog.entries.remove(previousId);
      catalog.retired[previousId] = previous;
    }
    catalog.entries[id] = _SavedServer(profile, newRef);
    if (activate || catalog.activeId == previousId) catalog.activeId = id;
    try {
      await _writeCatalog(catalog);
    } catch (_) {
      if (newRef != null && newRef != oldRef) {
        await secureStorage.delete(key: '$_credentialsPrefix$newRef');
      }
      rethrow;
    }
    if (previousId == id && oldRef != null && oldRef != newRef) {
      try {
        await secureStorage.delete(key: '$_credentialsPrefix$oldRef');
      } on Exception {
        // A later save overwrites the inactive slot.
      }
    }
  });

  static String _credentialSlot(ConnectionProfile profile, String? previous) {
    final namespace = base64Url.encode(utf8.encode(profile.instanceId));
    return previous == '$namespace.a' ? '$namespace.b' : '$namespace.a';
  }

  Future<void> selectServer(String instanceId) => _withCatalog(() async {
    final catalog = await _readCatalog();
    if (!catalog.entries.containsKey(instanceId)) {
      throw StateError('Unknown server');
    }
    catalog.activeId = instanceId;
    await _writeCatalog(catalog);
  });

  Future<void> deleteProfile(String instanceId) => _withCatalog(() async {
    final catalog = await _readCatalog();
    final server = catalog.entries.remove(instanceId);
    if (server == null) return;
    catalog.retired[instanceId] = server;
    if (catalog.activeId == instanceId) catalog.activeId = null;
    await _writeCatalog(catalog);
  });

  Future<void> finishServerCleanup(
    Future<void> Function(String instanceId) clearCache,
  ) => _withCatalog(() async {
    final catalog = await _readCatalog();
    for (final entry in catalog.retired.entries.toList()) {
      final id = entry.key;
      final server = entry.value;
      final profile = server.profile;
      await Future.wait([
        deleteDashboardCredential(id),
        _removeDashboardHome(id),
        clearCache(id),
        if (profile.usesSsh) ...[
          _deleteSshCredentials(profile, server.credentialsRef),
          removePin(profile.sshPinKey),
          forgetPort(profile),
        ],
      ]);
      catalog.retired.remove(id);
      await _writeCatalog(catalog);
    }
    if (await preferences.getString(profileKey) != null) {
      await preferences.remove(profileKey);
    }
  });

  Future<void> _deleteSshCredentials(
    ConnectionProfile profile,
    String? legacyRef,
  ) async {
    if (!profile.usesSsh) return;
    final first = _credentialSlot(profile, null);
    for (final slot in [first, _credentialSlot(profile, first)]) {
      await secureStorage.delete(key: '$_credentialsPrefix$slot');
    }
    if (profile.id == null || legacyRef == 'a' || legacyRef == 'b') {
      await secureStorage.delete(key: '${_credentialsPrefix}a');
      await secureStorage.delete(key: '${_credentialsPrefix}b');
    }
  }

  Future<String?> readPin(String endpoint) =>
      secureStorage.read(key: '$_pinPrefix$endpoint');

  Future<void> writePin(String endpoint, String pin) =>
      secureStorage.write(key: '$_pinPrefix$endpoint', value: pin);

  Future<void> removePin(String endpoint) =>
      secureStorage.delete(key: '$_pinPrefix$endpoint');

  String _portKey(ConnectionProfile profile) =>
      'webui.port.${base64Url.encode(utf8.encode(profile.instanceId))}';

  Future<int?> preferredPort(ConnectionProfile profile) async {
    final port = await preferences.getInt(_portKey(profile));
    if (port != null || profile.id != null) {
      return port != null && port > 0 && port <= 65535 ? port : null;
    }
    final raw = await preferences.getString('webui.origin');
    if (raw == null) return null;
    try {
      if (jsonDecode(raw)
          case {'identity': final String id, 'port': final int port}
          when id == profile.instanceId && port > 0 && port <= 65535) {
        return port;
      }
    } on FormatException {
      // A damaged legacy preference can be replaced by the next tunnel bind.
    }
    return null;
  }

  Future<void> savePort(ConnectionProfile profile, int port) =>
      preferences.setInt(_portKey(profile), port);

  Future<void> forgetPort(ConnectionProfile profile) async {
    await preferences.remove(_portKey(profile));
    if (profile.id == null) await preferences.remove('webui.origin');
  }
}

class _SavedServer {
  const _SavedServer(this.profile, this.credentialsRef);

  factory _SavedServer.fromJson(Map<String, dynamic> json) => _SavedServer(
    ConnectionProfile.fromJson(json['profile'] as Map<String, dynamic>),
    json['credentialsRef'] as String?,
  );

  final ConnectionProfile profile;
  final String? credentialsRef;

  Map<String, Object?> toJson() => {
    'profile': profile.toJson(),
    'credentialsRef': credentialsRef,
  };
}

class _ServerCatalog {
  _ServerCatalog({
    this.activeId,
    Map<String, _SavedServer>? entries,
    Map<String, _SavedServer>? retired,
  }) : entries = entries ?? {},
       retired = retired ?? {};

  factory _ServerCatalog.fromJson(Map<String, dynamic> json) {
    Map<String, _SavedServer> decode(String key) => {
      for (final data
          in (json[key] as List? ?? []).cast<Map<String, dynamic>>())
        (data['instanceId'] as String): _SavedServer.fromJson(data),
    };
    return _ServerCatalog(
      activeId: json['active'] as String?,
      entries: decode('servers'),
      retired: decode('retired'),
    );
  }

  String? activeId;
  final Map<String, _SavedServer> entries;
  final Map<String, _SavedServer> retired;

  Map<String, Object?> toJson() {
    List<Map<String, Object?>> encode(Map<String, _SavedServer> entries) => [
      for (final entry in entries.entries)
        {'instanceId': entry.key, ...entry.value.toJson()},
    ];
    return {
      'active': activeId,
      'servers': encode(entries),
      'retired': encode(retired),
    };
  }
}
