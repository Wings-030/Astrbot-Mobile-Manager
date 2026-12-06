// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart'
    show AEADParameters, AESEngine, GCMBlockCipher, KeyParameter;

import '../../core/storage/connection_store.dart';
import '../local/dashboard_database.dart';

class ChatPrivateCache {
  ChatPrivateCache(this._database, this._store);

  static const _nonceSize = 12;
  static const _maxPayload = 1024 * 1024;
  final DashboardDatabase _database;
  final ConnectionStore _store;
  final _random = Random.secure();
  final _versions = <String, int>{};
  AccountScope? _scope;
  Object? _channel;
  int _identity = 0;
  int _channelGeneration = 0;

  void bind(AccountScope? scope, Object? channel) {
    if (_scope != scope) {
      _identity++;
      _versions.clear();
    }
    if (_scope != scope || _channel != channel) _channelGeneration++;
    _scope = scope;
    _channel = channel;
  }

  Future<Object?> read(String query, int page) async {
    final scope = _scope;
    if (scope == null) return null;
    final identity = _identity;
    final subject = _subject(query);
    final version = _versions[subject];
    bool current() =>
        _identity == identity &&
        _scope == scope &&
        _versions[subject] == version;
    try {
      final row = await _database.readChatPage(scope, subject, page);
      if (!current() || row == null || row.payload.length < _nonceSize + 16)
        return null;
      final key = await _store.chatCacheKey(
        scope.instanceId,
        current,
        create: false,
      );
      if (!current() || key == null) return null;
      final nonce = Uint8List.sublistView(row.payload, 0, _nonceSize);
      final cipher = _cipher(false, key, nonce, scope, subject, page);
      return jsonDecode(
        utf8.decode(
          cipher.process(Uint8List.sublistView(row.payload, _nonceSize)),
        ),
      );
    } on Exception {
      // Corrupt, expired or orphaned cache entries can be replaced by the next read.
      return null;
    }
  }

  Future<void> Function(Object? data) writer(
    String query,
    int page, {
    bool replaceTail = false,
  }) {
    final scope = _scope;
    final channel = _channel;
    final identity = _identity;
    final generation = _channelGeneration;
    final subject = _subject(query);
    var version = _versions[subject];
    return (data) async {
      if (scope == null || channel == null) return;
      bool current() =>
          _identity == identity &&
          _scope == scope &&
          _channelGeneration == generation &&
          _versions[subject] == version;
      if (!current()) return;
      try {
        final cleartext = utf8.encode(jsonEncode(data));
        if (cleartext.length > _maxPayload) return;
        final key = await _store.chatCacheKey(
          scope.instanceId,
          current,
          create: true,
        );
        if (!current() || key == null) return;
        if (replaceTail) {
          final nextVersion = (version ?? 0) + 1;
          _versions[subject] = nextVersion;
          version = nextVersion;
        }
        final nonce = Uint8List.fromList(
          List.generate(_nonceSize, (_) => _random.nextInt(256)),
        );
        final cipher = _cipher(true, key, nonce, scope, subject, page);
        final sealed = cipher.process(cleartext);
        await _database.saveChatPage(
          scope,
          subject,
          page,
          (BytesBuilder(copy: false)
                ..add(nonce)
                ..add(sealed))
              .takeBytes(),
          current,
          replaceTail: replaceTail,
        );
      } on Exception {
        // A cache failure does not discard an authenticated server result.
      }
    };
  }

  Future<void> Function() invalidator(String query) {
    final scope = _scope;
    final identity = _identity;
    return () async {
      if (scope == null || _identity != identity) return;
      final subject = _subject(query);
      _versions[subject] = (_versions[subject] ?? 0) + 1;
      try {
        await _database.clearChatSubject(scope, subject);
      } on Exception {
        // A new successful remote read can still replace the snapshot.
      }
    };
  }

  static String _subject(String query) =>
      sha256.convert(utf8.encode(query)).toString();

  static GCMBlockCipher _cipher(
    bool encrypt,
    Uint8List key,
    Uint8List nonce,
    AccountScope scope,
    String subject,
    int page,
  ) => GCMBlockCipher(AESEngine())
    ..init(
      encrypt,
      AEADParameters(
        KeyParameter(key),
        128,
        nonce,
        utf8.encode(
          jsonEncode([
            'astrbot-chat-v1',
            scope.instanceId,
            scope.accountId,
            subject,
            page,
          ]),
        ),
      ),
    );
}
