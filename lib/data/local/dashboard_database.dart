// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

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

@DriftDatabase(tables: [ResourceSnapshots])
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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration =>
      MigrationStrategy(onCreate: (migrator) => migrator.createAll());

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
  /// remain untouched. An authoritative empty collection is still an entry.
  Future<void> replaceSnapshots(
    AccountScope scope,
    String resource,
    Map<String, String> snapshots, {
    required DateTime syncedAt,
    required bool Function() isCurrent,
  }) async {
    try {
      await transaction(() async {
        if (!isCurrent()) return;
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

  Future<void> clearAccount(AccountScope scope) async {
    await (delete(
      resourceSnapshots,
    )..where((table) => _forAccount(table, scope))).go();
  }

  Future<void> clearInstance(String instanceId) async {
    await (delete(
      resourceSnapshots,
    )..where((table) => table.instanceId.equals(instanceId))).go();
  }
}

class _InvalidatedSnapshot implements Exception {
  const _InvalidatedSnapshot();
}
