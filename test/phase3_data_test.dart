// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:astrbot_mobile_manager/core/api/astrbot_api.dart';
import 'package:astrbot_mobile_manager/data/local/dashboard_database.dart';
import 'package:astrbot_mobile_manager/data/overview/live_overview_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final account = accountScope('server-a', 'panel', 'pin');
  final differentAccount = accountScope('server-a', 'guest', 'pin');
  final differentInstance = accountScope('server-b', 'panel', 'pin');
  final otherHostKey = accountScope('server-a', 'panel', 'different-pin');

  test('A v1 database retains snapshots and gains the v2 chat table', () async {
    final database = DashboardDatabase(
      NativeDatabase.memory(
        setup: (db) {
          db.execute('''
          CREATE TABLE resource_snapshots (
            instance_id TEXT NOT NULL,
            account_id TEXT NOT NULL,
            resource TEXT NOT NULL,
            query_scope TEXT NOT NULL,
            payload TEXT NOT NULL,
            synced_at_ms INTEGER NOT NULL,
            PRIMARY KEY (instance_id, account_id, resource, query_scope)
          )
        ''');
          db.execute('PRAGMA user_version = 1');
          db.execute(
            'INSERT INTO resource_snapshots VALUES (?, ?, ?, ?, ?, ?)',
            [
              account.instanceId,
              account.accountId,
              'overview.v1',
              'activity',
              '{"messages":5}',
              1,
            ],
          );
        },
      ),
    );
    addTearDown(database.close);

    final saved = await database
        .watchResourceParts(account, 'overview.v1')
        .first;
    expect(saved.single.payload, '{"messages":5}');
    expect(await database.readChatPage(account, 'fixture-chat', 1), isNull);

    final payload = Uint8List.fromList([0, 42, 255]);
    await database.saveChatPage(
      account,
      'fixture-chat',
      1,
      payload,
      () => true,
    );
    expect(
      (await database.readChatPage(account, 'fixture-chat', 1))?.payload,
      payload,
    );
    expect(
      await database.readChatPage(differentInstance, 'fixture-chat', 1),
      isNull,
    );
  });

  test(
    'SQLite streams preserve scope isolation and authoritative empty results',
    () async {
      final database = DashboardDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final time = DateTime.utc(2026, 12, 5);
      Future<void> save(AccountScope scope, Map<String, String> values) =>
          database.replaceSnapshots(
            scope,
            'services',
            values,
            syncedAt: time,
            isCurrent: () => true,
          );
      Stream<List<ResourceSnapshot>> watch(AccountScope scope, String query) =>
          database.watchResource(scope, 'services', queryScope: query);

      await save(account, {'all': '["original"]', 'filtered': '["filtered"]'});
      for (final scope in [differentAccount, differentInstance, otherHostKey]) {
        expect(await watch(scope, 'all').first, isEmpty);
        await save(scope, {'all': '["isolated"]'});
      }
      final events = StreamIterator(watch(account, 'all'));
      addTearDown(events.cancel);
      expect(await events.moveNext(), isTrue);
      expect(events.current.single.payload, '["original"]');
      await save(account, {'all': '[]'});
      expect(await events.moveNext(), isTrue);
      expect(events.current.single.payload, '[]');
      expect(
        (await watch(account, 'filtered').first).single.payload,
        '["filtered"]',
      );
      await database.clearAccount(account);
      expect(await events.moveNext(), isTrue);
      expect(events.current, isEmpty);
      expect(await watch(differentAccount, 'all').first, isNotEmpty);
      await database.clearInstance('server-a');
      expect(await watch(differentAccount, 'all').first, isEmpty);
      expect(await watch(otherHostKey, 'all').first, isEmpty);
      expect(await watch(differentInstance, 'all').first, isNotEmpty);
    },
  );

  test('a lost lease rolls back all snapshot parts in a transaction', () async {
    final database = DashboardDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    var checks = 0;
    await database.replaceSnapshots(
      account,
      'test',
      {'a': '[]', 'b': '[]'},
      syncedAt: DateTime.utc(2026),
      isCurrent: () => ++checks == 1,
    );
    expect(await database.watchResourceParts(account, 'test').first, isEmpty);
  });

  test('only a complete current snapshot removes missing parts', () async {
    final database = DashboardDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final time = DateTime.utc(2026, 12, 5);
    Future<void> save(
      AccountScope scope,
      Map<String, String> values, {
      bool complete = false,
      bool Function()? current,
    }) => database.replaceSnapshots(
      scope,
      'services',
      values,
      syncedAt: time,
      isCurrent: current ?? () => true,
      complete: complete,
    );
    Future<Set<String>> parts(AccountScope scope) async {
      final rows = await database.watchResourceParts(scope, 'services').first;
      return {for (final row in rows) row.queryScope};
    }

    await save(account, {'a': '[]', 'b': '[]'});
    await save(differentAccount, {'b': '[]'});
    await save(account, {'a': '[1]'});
    expect(await parts(account), {'a', 'b'});

    var checks = 0;
    await save(
      account,
      {'a': '[2]'},
      complete: true,
      current: () => ++checks == 1,
    );
    expect(await parts(account), {'a', 'b'});

    await save(account, {'a': '[2]'}, complete: true);
    expect(await parts(account), {'a'});
    expect(await parts(differentAccount), {'b'});
  });

  test('Live restores a cold cache and preserves optional failures until an empty authoritative refresh', () async {
    final directory = await Directory.systemTemp.createTemp('phase3-cache-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/database.sqlite');
    var now = DateTime.utc(2026, 12, 5);
    final firstDatabase = DashboardDatabase(NativeDatabase(file));
    final first = LiveOverviewRepository(
      firstDatabase,
      () async => _overview(now),
    );
    first.bind(account, channel: Object());
    await first.refresh();
    first.dispose();
    await firstDatabase.close();

    final database = DashboardDatabase(NativeDatabase(file));
    addTearDown(database.close);
    late Future<AstrBotOverview> Function() request;
    final live = LiveOverviewRepository(
      database,
      () => request(),
      clock: () => now,
    );
    addTearDown(live.dispose);
    final read = Completer<void>();
    live.addListener(() {
      if (!read.isCompleted && live.state.data != null) read.complete();
    });
    live.bind(account, channel: null);
    await read.future;
    expect(live.state.cached, isTrue);
    expect(live.state.data?.onlinePlatforms, 1);
    expect(live.state.data?.messages, 5);
    expect(live.state.data?.hostResources?.cpuPercent, 27.5);

    var calls = 0;
    final response = Completer<AstrBotOverview>();
    request = () {
      calls++;
      return response.future;
    };
    now = now.add(const Duration(minutes: 3));
    live.bind(account, channel: Object());
    final refresh = live.refresh(force: true);
    expect(identical(refresh, live.refresh()), isTrue);
    response.complete(_overview(now, platforms: null, messages: 6, host: null));
    await refresh;
    expect(calls, 1);
    expect(live.state.data?.messages, 6);
    expect(live.state.data?.onlinePlatforms, 1);
    expect(live.state.data?.hostResources?.cpuPercent, 27.5);
    expect(live.state.data?.hostObservedAt?.isBefore(now), isTrue);
    expect(live.state.partial, isTrue);

    request = () async =>
        throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    await live.refresh(force: true);
    expect(live.state.problem, AstrBotApiProblem.unavailable);
    expect(live.state.data?.messages, 6);
    expect(live.state.cached, isTrue);

    now = now.add(const Duration(minutes: 1));
    request = () async => _overview(now, platforms: []);
    await live.refresh(force: true);
    expect(live.state.data?.onlinePlatforms, 0);
    expect(live.state.partial, isFalse);
    request = () async {
      fail('The fresh scope must not trigger another read');
    };
    await live.refresh();
    now = now.add(const Duration(minutes: 3));
    expect(live.state.cached, isTrue);
    live.bind(null, channel: null);
    expect(live.state.data, isNull);
  });

  test(
    'a response arriving after account invalidation cannot repopulate SQLite',
    () async {
      final database = DashboardDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final response = Completer<AstrBotOverview>();
      final started = Completer<void>();
      final live = LiveOverviewRepository(database, () {
        started.complete();
        return response.future;
      });
      addTearDown(live.dispose);
      live.bind(account, channel: Object());
      final refresh = live.refresh();
      await started.future;
      live.bind(null, channel: null);
      await database.clearInstance(account.instanceId);
      response.complete(_overview(DateTime.utc(2026)));
      await refresh;
      expect(live.state.data, isNull);
      expect(
        await database.watchResourceParts(account, 'overview.v1').first,
        isEmpty,
      );
    },
  );
}

AstrBotOverview _overview(
  DateTime time, {
  int messages = 5,
  List<DashboardService>? platforms = const [
    (name: 'private-server-label', detail: 'private-detail', status: '运行中'),
  ],
  HostResources? host = const HostResources(
    uptimeSeconds: 3600,
    cpuPercent: 27.5,
    memory: (used: 2147483648, total: 8589934592),
  ),
}) => AstrBotOverview(
  today: (messages: messages, tokens: 42, activeSessions: 1),
  yesterday: (messages: null, tokens: null, activeSessions: null),
  fetchedAt: time,
  startedAt: time.subtract(const Duration(hours: 1)),
  messageSeries: [messages],
  tokenSeries: const [42],
  platforms: platforms,
  providers: const [],
  plugins: const [],
  hostResources: host,
  processResources: const ProcessResources(
    cpuPercent: 5,
    memoryMib: 255,
    threads: 8,
  ),
);
