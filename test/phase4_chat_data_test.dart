// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:astrbot_mobile_manager/data/conversations/chat_models.dart';
import 'package:astrbot_mobile_manager/data/conversations/chat_private_cache.dart';
import 'package:astrbot_mobile_manager/data/local/dashboard_database.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

void main() {
  test(
    'Chat pages are sealed, scoped, and unreadable after key removal',
    () async {
      final database = DashboardDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final store = testStore();
      final cache = ChatPrivateCache(database, store);
      final scope = accountScope('server', 'panel', 'pinned-host');
      final subject = sha256.convert(utf8.encode('session:fixture')).toString();
      final data = {
        'history': ['local test chat text'],
      };
      final channel = Object();

      cache.bind(scope, channel);
      await cache.writer('session:fixture', 1)(data);
      final row = await database.readChatPage(scope, subject, 1);
      expect(row, isNotNull);
      expect(
        latin1.decode(row!.payload),
        isNot(contains('local test chat text')),
      );
      cache.bind(scope, null);
      expect(await cache.read('session:fixture', 1), data);
      expect(await cache.read('session:fixture', 2), isNull);
      cache.bind(accountScope('server', 'other', 'pinned-host'), channel);
      expect(await cache.read('session:fixture', 1), isNull);

      cache.bind(scope, channel);
      final staleWrite = cache.writer('session:fixture', 2);
      cache.bind(null, null);
      await staleWrite(data);
      expect(await database.readChatPage(scope, subject, 2), isNull);
      await store.deleteDashboardCredential(scope.instanceId);
      cache.bind(scope, channel);
      expect(await cache.read('session:fixture', 1), isNull);
      await database.clearInstance(scope.instanceId);
      expect(await database.readChatPage(scope, subject, 1), isNull);
    },
  );

  test('chat cache tail stays within its channel and history window', () async {
    final database = DashboardDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final cache = ChatPrivateCache(database, testStore());
    final scope = accountScope('server', 'panel', 'pinned-host');
    final channel = Object();
    const query = 'session:fixture';
    cache.bind(scope, channel);
    await cache.writer(query, 1)(['head']);
    await cache.writer(query, 2)(['tail']);
    final beforeSuspend = cache.writer(query, 2);

    cache.bind(scope, null);
    cache.bind(scope, channel);
    await beforeSuspend(['stale']);
    expect(await cache.read(query, 2), ['tail']);

    final previousWindow = cache.writer(query, 2);
    await cache.writer(query, 1, replaceTail: true)(['updated']);
    await previousWindow(['stale']);
    expect(await cache.read(query, 1), ['updated']);
    expect(await cache.read(query, 2), isNull);
  });

  test(
    'History keeps supported message capabilities and scoped file references',
    () {
      final message = ChatMessage.fromHistory({
        'id': 22,
        'turn_id': 'turn-1',
        'created_at': '2026-12-05T00:00:00Z',
        'can_retry': true,
        'content': {
          'type': 'bot',
          'message': [
            {'type': 'plain', 'text': 'reply'},
            {
              'type': 'file',
              'filename': 'report.txt',
              'url': '/api/v1/files/tokens/sample-token',
            },
            {'type': 'view'},
          ],
        },
      });
      expect(message.id, '22');
      expect(message.turnId, 'turn-1');
      expect(message.text, 'reply');
      expect(message.canRetry, isTrue);
      expect(message.hasPluginView, isTrue);
      expect(message.attachments.single.fileToken, 'sample-token');
      expect(
        ChatAttachment.fromJson({
          'type': 'image',
          'url': 'https://other.invalid/api/v1/files/tokens/same-path',
        }).canDownload,
        isFalse,
      );
    },
  );
}
