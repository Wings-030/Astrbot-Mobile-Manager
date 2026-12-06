// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_api.dart';
import '../local/dashboard_database.dart';
import '../sync/refresh_gate.dart';
import 'overview_repository.dart';

enum _Part {
  activity,
  startedAt,
  tokenTrend,
  platforms,
  providers,
  plugins,
  hostResources,
  processResources,
}

typedef _Snapshot = ({int syncedAt, Object? value});

class LiveOverviewRepository extends ChangeNotifier
    implements OverviewRepository {
  LiveOverviewRepository(
    this._database,
    this._fetch, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _resource = 'overview.v1';
  static const _maxAge = Duration(minutes: 2);

  final DashboardDatabase _database;
  final Future<AstrBotOverview> Function() _fetch;
  final DateTime Function() _clock;
  final _gate = RefreshGate();
  final _parts = <_Part, _Snapshot>{};
  StreamSubscription<List<ResourceSnapshot>>? _watch;
  AccountScope? _scope;
  Object? _channel;
  DateTime? _lastRefresh;
  bool _lastRefreshPartial = false;
  AstrBotApiProblem? _problem;
  bool _cacheFailed = false;
  bool _disposed = false;
  int _watchGeneration = 0;

  /// A non-null channel means the current credential was verified on it.
  void bind(AccountScope? scope, {required Object? channel}) {
    if (_scope == scope && _channel == channel) return;
    _gate.invalidate();
    _channel = channel;
    _lastRefresh = null;
    _lastRefreshPartial = false;
    _problem = null;
    if (_scope != scope) {
      _scope = scope;
      _parts.clear();
      _cacheFailed = false;
      _watchCache(scope);
    }
    notifyListeners();
    if (scope != null && channel != null) unawaited(refresh());
  }

  void _watchCache(AccountScope? scope) {
    final generation = ++_watchGeneration;
    unawaited(_watch?.cancel());
    _watch = null;
    if (scope == null) return;
    _watch = _database
        .watchResourceParts(scope, _resource)
        .listen(
          (rows) {
            if (generation != _watchGeneration) return;
            try {
              final decoded = {
                for (final part in _Part.values)
                  for (final row in rows)
                    if (row.queryScope == part.name)
                      part: (
                        syncedAt: row.syncedAtMs,
                        value: jsonDecode(row.payload),
                      ),
              };
              // Decode the complete read before publishing it.
              _decode(decoded);
              _merge(decoded);
              _cacheFailed = false;
            } catch (_) {
              _cacheFailed = true;
            }
            notifyListeners();
          },
          onError: (Object _) {
            if (generation != _watchGeneration) return;
            _cacheFailed = true;
            notifyListeners();
          },
        );
  }

  @override
  Future<void> refresh({bool force = false}) {
    final scope = _scope;
    if (_disposed || scope == null || _channel == null) return Future.value();
    if (force && _cacheFailed) _watchCache(scope);
    return _gate.run(
      now: _clock(),
      maxAge: _maxAge,
      force: force,
      onChanged: notifyListeners,
      refresh: (current) async {
        _problem = null;
        AstrBotOverview remote;
        try {
          remote = await _fetch();
        } on AstrBotApiException catch (error) {
          if (current()) _problem = error.problem;
          return false;
        }
        if (!current()) return false;

        final time = remote.fetchedAt;
        final parts = _encode(remote);
        try {
          await _database.replaceSnapshots(
            scope,
            _resource,
            parts.map((part, value) => MapEntry(part.name, jsonEncode(value))),
            syncedAt: time,
            isCurrent: current,
            complete: parts.length == _Part.values.length,
          );
          if (current()) _cacheFailed = false;
        } catch (_) {
          if (current()) _cacheFailed = true;
        }
        if (!current()) return false;
        _merge(
          parts.map(
            (part, value) => MapEntry(part, (
              syncedAt: time.millisecondsSinceEpoch,
              value: value,
            )),
          ),
        );
        _lastRefresh = _clock();
        _lastRefreshPartial = parts.length != _Part.values.length;
        return !_lastRefreshPartial && !_cacheFailed;
      },
    );
  }

  void _merge(Map<_Part, _Snapshot> parts) {
    for (final MapEntry(key: part, value: snapshot) in parts.entries) {
      if ((_parts[part]?.syncedAt ?? 0) <= snapshot.syncedAt) {
        _parts[part] = snapshot;
      }
    }
  }

  @override
  OverviewState get state {
    final now = _clock();
    final data = _decode(_parts);
    final lastRefresh = _lastRefresh;
    final activitySyncTime = _parts[_Part.activity]?.syncedAt;
    final partial =
        _lastRefreshPartial ||
        _Part.values.any((part) => _parts[part]?.syncedAt != activitySyncTime);
    return OverviewState(
      online: _channel != null,
      now: now,
      data: data,
      cached:
          data != null &&
          (lastRefresh == null ||
              _problem != null ||
              now.difference(lastRefresh) >= _maxAge),
      partial: data != null && partial,
      refreshing: _gate.refreshing,
      cacheFailed: _cacheFailed,
      problem: _problem,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _gate.invalidate();
    _watchGeneration++;
    unawaited(_watch?.cancel());
    super.dispose();
  }

  // Persist only derived counts, timestamps and numeric trend values.
  static Map<_Part, Object?> _encode(AstrBotOverview remote) => {
    _Part.activity: {
      'messages': remote.today.messages,
      'tokens': remote.today.tokens,
      'activeSessions': remote.today.activeSessions,
      'series': remote.messageSeries,
    },
    _Part.startedAt: ?remote.startedAt?.millisecondsSinceEpoch,
    _Part.tokenTrend: ?remote.tokenSeries,
    if (remote.platforms case final platforms?)
      _Part.platforms: {
        'online': platforms.where((item) => item.status == '运行中').length,
        'failed': platforms.any((item) => item.status == '异常'),
      },
    if (remote.providers case final providers?)
      _Part.providers: providers.where((item) => item.status == '已启用').length,
    if (remote.plugins case final plugins?)
      _Part.plugins: plugins.where((item) => item.status == '已启用').length,
    _Part.hostResources: ?remote.hostResources?.toJson(),
    _Part.processResources: ?remote.processResources?.toJson(),
  };

  static OverviewData? _decode(Map<_Part, _Snapshot> parts) {
    final activity = parts[_Part.activity];
    if (activity == null) return null;
    final values = activity.value as Map<String, dynamic>;
    final platform = parts[_Part.platforms]?.value as Map<String, dynamic>?;
    final startedAt = parts[_Part.startedAt]?.value as int?;
    List<int> series(Object? value) =>
        value == null ? const [] : List<int>.unmodifiable(value as List);
    DateTime? observed(_Part part) => switch (parts[part]) {
      (syncedAt: final time, value: _) => DateTime.fromMillisecondsSinceEpoch(
        time,
      ),
      null => null,
    };
    return OverviewData(
      observedAt: DateTime.fromMillisecondsSinceEpoch(activity.syncedAt),
      startedAt: startedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(startedAt),
      messages: values['messages'] as int?,
      tokens: values['tokens'] as int?,
      activeSessions: values['activeSessions'] as int?,
      messageSeries: series(values['series']),
      tokenSeries: series(parts[_Part.tokenTrend]?.value),
      onlinePlatforms: platform?['online'] as int?,
      availableProviders: parts[_Part.providers]?.value as int?,
      enabledPlugins: parts[_Part.plugins]?.value as int?,
      hasServiceFailures: platform?['failed'] as bool?,
      hostResources: HostResources.parse(parts[_Part.hostResources]?.value),
      processResources: ProcessResources.parse(
        parts[_Part.processResources]?.value,
      ),
      hostObservedAt: observed(_Part.hostResources),
      processObservedAt: observed(_Part.processResources),
    );
  }
}
