// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../data/overview/log_repository.dart';
import 'demo_store.dart';

class DemoLogRepository implements LogRepository {
  const DemoLogRepository(this._store);

  final DemoStore _store;

  @override
  LogState get state => LogState(
    entries: List.unmodifiable(
      [
        for (final entry in _store.management.logs)
          DashboardLog(
            at: entry.at,
            level: entry.level,
            source: entry.source,
            message: entry.message,
            traceId: entry.trace,
            id: entry.id,
          ),
      ]..sort((a, b) {
        final order = a.at.compareTo(b.at);
        return order == 0 ? a.id.compareTo(b.id) : order;
      }),
    ),
    connection: LogConnection.sample,
    now: _store.now,
    historyGeneration: _store.management.logGeneration,
  );

  @override
  void addListener(void Function() listener) => _store.addListener(listener);

  @override
  void removeListener(void Function() listener) =>
      _store.removeListener(listener);
}
