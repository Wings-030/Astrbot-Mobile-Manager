// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

part 'dashboard_database.g.dart';

typedef AccountScope = ({String instanceId, String accountId});

AccountScope accountScope(String instanceId, String username, String hostPin) =>
    (
      instanceId: instanceId,
      accountId: sha256
          .convert(utf8.encode(jsonEncode([hostPin, username])))
          .toString(),
    );

class ResourceSnapshots extends Table {
  TextColumn get instanceId => text()();
  TextColumn get accountId => text()();
  TextColumn get resource => text()();
  TextColumn get queryScope => text()();
  TextColumn get payload => text()();
  IntColumn get syncedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {
    instanceId,
    accountId,
    resource,
    queryScope,
  };
}

class ChatCachePages extends Table {
  TextColumn get instanceId => text()();
  TextColumn get accountId => text()();
  TextColumn get subject => text()();
  IntColumn get page => integer()();
  BlobColumn get payload => blob()();
  IntColumn get syncedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {instanceId, accountId, subject, page};
}

@DriftDatabase(tables: [ResourceSnapshots, ChatCachePages])
class DashboardDatabase extends _$DashboardDatabase {
  DashboardDatabase(super.executor);

  DashboardDatabase.live()
    : this(
        LazyDatabase(() async {
          final directory = await getApplicationSupportDirectory();
          return NativeDatabase.createInBackground(
            File('${directory.path}${Platform.pathSeparator}dashboard.sqlite'),
          );
        }),
      );

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {
      if (from < 2) await migrator.createTable(chatCachePages);
    },
  );

  Future<ChatCachePage?> readChatPage(
    AccountScope scope,
    String subject,
    int page,
  ) =>
      (select(chatCachePages)..where(
            (row) =>
                row.instanceId.equals(scope.instanceId) &
                row.accountId.equals(scope.accountId) &
                row.subject.equals(subject) &
                row.page.equals(page) &
                row.syncedAtMs.isBiggerOrEqualValue(_chatCutoff),
          ))
          .getSingleOrNull();

  Future<void> saveChatPage(
    AccountScope scope,
    String subject,
    int page,
    Uint8List payload,
    bool Function() isCurrent, {
    bool replaceTail = false,
  }) async {
    try {
      await transaction(() async {
        if (!isCurrent()) return;
        await into(chatCachePages).insertOnConflictUpdate(
          ChatCachePagesCompanion.insert(
            instanceId: scope.instanceId,
            accountId: scope.accountId,
            subject: subject,
            page: page,
            payload: payload,
            syncedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        if (replaceTail) {
          await (delete(chatCachePages)..where(
                (row) =>
                    row.instanceId.equals(scope.instanceId) &
                    row.accountId.equals(scope.accountId) &
                    row.subject.equals(subject) &
                    row.page.isBiggerThanValue(page),
              ))
              .go();
        }
        await customUpdate(
          '''
          DELETE FROM chat_cache_pages WHERE synced_at_ms < ? OR rowid IN (
            SELECT rowid FROM chat_cache_pages WHERE instance_id = ? AND account_id = ?
            ORDER BY synced_at_ms DESC, rowid DESC LIMIT -1 OFFSET 64
          )
        ''',
          variables: [
            Variable(_chatCutoff),
            Variable(scope.instanceId),
            Variable(scope.accountId),
          ],
          updates: {chatCachePages},
        );
        if (!isCurrent()) throw const _InvalidatedSnapshot();
      });
    } on _InvalidatedSnapshot {
      // Discard the transaction if the credential or channel changed during the write.
    }
  }

  Future<void> clearChatSubject(AccountScope scope, String subject) async {
    await (delete(chatCachePages)..where(
          (row) =>
              row.instanceId.equals(scope.instanceId) &
              row.accountId.equals(scope.accountId) &
              row.subject.equals(subject),
        ))
        .go();
  }

  static int get _chatCutoff =>
      DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;

  Expression<bool> _forAccount(ResourceSnapshots table, AccountScope scope) =>
      table.instanceId.equals(scope.instanceId) &
      table.accountId.equals(scope.accountId);

  Stream<List<ResourceSnapshot>> watchResource(
    AccountScope scope,
    String resource, {
    required String queryScope,
  }) =>
      (select(resourceSnapshots)..where(
            (table) =>
                _forAccount(table, scope) &
                table.resource.equals(resource) &
                table.queryScope.equals(queryScope),
          ))
          .watch();

  Stream<List<ResourceSnapshot>> watchResourceParts(
    AccountScope scope,
    String resource,
  ) =>
      (select(resourceSnapshots)..where(
            (table) =>
                _forAccount(table, scope) & table.resource.equals(resource),
          ))
          .watch();

  /// Each entry is a complete result for its own query scope. Omitted scopes
  /// remain untouched unless the caller has the complete resource snapshot.
  Future<void> replaceSnapshots(
    AccountScope scope,
    String resource,
    Map<String, String> snapshots, {
    required DateTime syncedAt,
    required bool Function() isCurrent,
    bool complete = false,
  }) async {
    try {
      await transaction(() async {
        if (!isCurrent()) return;
        if (complete) {
          await (delete(resourceSnapshots)..where((table) {
                final selected =
                    _forAccount(table, scope) & table.resource.equals(resource);
                return snapshots.isEmpty
                    ? selected
                    : selected & table.queryScope.isNotIn(snapshots.keys);
              }))
              .go();
        }
        await batch((batch) {
          batch.insertAllOnConflictUpdate(resourceSnapshots, [
            for (final MapEntry(key: query, value: payload)
                in snapshots.entries)
              ResourceSnapshotsCompanion.insert(
                instanceId: scope.instanceId,
                accountId: scope.accountId,
                resource: resource,
                queryScope: query,
                payload: payload,
                syncedAtMs: syncedAt.millisecondsSinceEpoch,
              ),
          ]);
        });
        if (!isCurrent()) throw const _InvalidatedSnapshot();
      });
    } on _InvalidatedSnapshot {
      // The transaction was rolled back after its authentication or channel changed.
    }
  }

  Future<void> clearAccount(AccountScope scope) => transaction(() async {
    await (delete(
      resourceSnapshots,
    )..where((table) => _forAccount(table, scope))).go();
    await (delete(chatCachePages)..where(
          (row) =>
              row.instanceId.equals(scope.instanceId) &
              row.accountId.equals(scope.accountId),
        ))
        .go();
  });

  Future<void> clearInstance(String instanceId) => transaction(() async {
    await (delete(
      resourceSnapshots,
    )..where((row) => row.instanceId.equals(instanceId))).go();
    await (delete(
      chatCachePages,
    )..where((row) => row.instanceId.equals(instanceId))).go();
  });
}

class _InvalidatedSnapshot implements Exception {
  const _InvalidatedSnapshot();
}
