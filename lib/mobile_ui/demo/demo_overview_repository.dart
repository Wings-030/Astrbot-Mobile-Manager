// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/dashboard_resources.dart';
import '../../data/overview/overview_repository.dart';
import 'demo_data.dart';
import 'demo_store.dart';

class DemoOverviewRepository implements OverviewRepository {
  const DemoOverviewRepository(this._store);

  final DemoStore _store;

  @override
  OverviewState get state {
    final sample = _store.snapshot;
    final buckets = sample.activityBuckets(DemoActivityRange.day);
    return OverviewState(
      online: sample.connected,
      now: sample.now,
      cached: !sample.connected && sample.hasSnapshot,
      data: sample.hasSnapshot
          ? OverviewData(
              observedAt: sample.observedAt,
              startedAt: sample.startedAt,
              messages: buckets.isEmpty ? null : sample.todayMessages,
              tokens: buckets.isEmpty ? null : sample.todayTokens,
              activeSessions: sample.sessions.length,
              messageSeries: [for (final bucket in buckets) bucket.messages],
              tokenSeries: [for (final bucket in buckets) bucket.tokens],
              onlinePlatforms: sample.onlinePlatforms,
              availableProviders: sample.availableProviders,
              enabledPlugins: sample.enabledPlugins,
              hasServiceFailures: sample.hasServiceFailures,
              hostResources: HostResources(
                uptimeSeconds: sample.observedAt
                    .difference(sample.startedAt)
                    .inSeconds,
                cpuPercent: 23.4,
                memory: (used: 3500 * 1048576, total: 8192 * 1048576),
                disk: (used: 48 * 1073741824, total: 128 * 1073741824),
              ),
              processResources: const ProcessResources(
                cpuPercent: 8.7,
                memoryMib: 412,
                threads: 12,
              ),
              hostObservedAt: sample.observedAt,
              processObservedAt: sample.observedAt,
            )
          : null,
    );
  }

  @override
  void addListener(void Function() listener) => _store.addListener(listener);

  @override
  void removeListener(void Function() listener) =>
      _store.removeListener(listener);

  @override
  Future<void> refresh({bool force = false}) async =>
      _store.advance(Duration.zero);
}
