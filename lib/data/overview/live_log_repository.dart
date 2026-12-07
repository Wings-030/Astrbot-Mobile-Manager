// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_sdk.dart';
import 'log_repository.dart';

typedef _LogKey = ({double timestamp, String level, String message});

class LiveLogRepository extends ChangeNotifier implements LogRepository {
  LiveLogRepository(this._sdk);

  static const _maxEntries = 5000;
  static const _maxPayloadBytes = 8 * 1024 * 1024;
  static final _ansi = RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]');

  final AstrBotSdk Function() _sdk;
  final _entries = SplayTreeMap<_LogKey, DashboardLog>((a, b) {
    final time = a.timestamp.compareTo(b.timestamp);
    if (time != 0) return time;
    final level = a.level.compareTo(b.level);
    return level == 0 ? a.message.compareTo(b.message) : level;
  });
  List<DashboardLog>? _snapshot;
  int _payloadBytes = 0;
  bool _hasOversizedEntries = false;
  int _historyGeneration = 0;
  int _nextId = 0;
  int? _accountGeneration;
  Object? _channel;
  bool _authorized = false;
  bool _visible = false;
  bool _historyLoading = false;
  int _retries = 0;
  String? _cursor;
  LogConnection _connection = LogConnection.stopped;
  AstrBotApiProblem? _historyProblem;
  AstrBotApiProblem? _liveProblem;
  CancelToken? _request;
  StreamSubscription<DashboardSseEvent>? _subscription;
  Timer? _retry;
  Timer? _publish;
  Timer? _stable;

  @override
  LogState get state => LogState(
    entries: _snapshot ??= List.unmodifiable(_entries.values),
    connection: _connection,
    now: DateTime.now(),
    historyLoading: _historyLoading,
    historyProblem: _historyProblem,
    liveProblem: _liveProblem,
    historyGeneration: _historyGeneration,
    hasOversizedEntries: _hasOversizedEntries,
  );

  void bind(
    Object? channel, {
    required bool authorized,
    required int accountGeneration,
  }) {
    final accountChanged = accountGeneration != _accountGeneration;
    if (channel == _channel && authorized == _authorized && !accountChanged) {
      return;
    }
    _channel = channel;
    _authorized = authorized;
    _accountGeneration = accountGeneration;
    if (!authorized || accountChanged) {
      _entries.clear();
      _snapshot = null;
      _payloadBytes = 0;
      _hasOversizedEntries = false;
      _historyGeneration++;
      _cursor = null;
      _historyProblem = null;
    }
    reload();
  }

  void setVisible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    reload();
  }

  Stream<List<int>> exportArchive(int? startTime, ApiCallOptions options) =>
      _sdk().exportLogs(redact: true, startTime: startTime, options: options);

  void reload() {
    _stop();
    _retries = 0;
    _liveProblem = null;
    if (!_visible || !_authorized || _channel == null) {
      _connection = _visible ? LogConnection.offline : LogConnection.stopped;
      notifyListeners();
      return;
    }
    unawaited(_connect());
  }

  Future<void> _connect() async {
    if (!_visible || !_authorized || _channel == null) return;
    final request = _request = CancelToken();
    _connection = LogConnection.connecting;
    _historyLoading = true;
    _historyProblem = null;
    _liveProblem = null;
    notifyListeners();

    await _readHistory(request, beforeSubscribe: true);
    if (!identical(_request, request)) return;

    var joined = false;
    try {
      _subscription = _sdk()
          .streamLiveLogs(
            lastEventID: _cursor,
            options: ApiCallOptions(
              cancellation: request,
              onSseOpen: () {
                if (!identical(_request, request)) return;
                _connection = LogConnection.live;
                _stable = Timer(const Duration(seconds: 20), () {
                  if (identical(_request, request)) _retries = 0;
                });
                notifyListeners();
              },
              onSseComment: (comment) {
                if (joined ||
                    comment != 'connected' ||
                    !identical(_request, request)) {
                  return;
                }
                joined = true;
                // v4.30.3 registers its queue after replaying the cache.
                unawaited(_readHistory(request, beforeSubscribe: false));
              },
            ),
          )
          .listen(
            (event) => _receive(request, event),
            onError: (Object error) => _interrupted(request, error),
            onDone: () => _interrupted(request),
          );
    } on AstrBotApiException catch (error) {
      _interrupted(request, error);
    }
  }

  Future<void> _readHistory(
    CancelToken request, {
    required bool beforeSubscribe,
  }) async {
    _historyLoading = true;
    if (!beforeSubscribe) notifyListeners();
    try {
      final document = await _sdk().getLogHistory(
        options: ApiCallOptions(cancellation: request, retryOnReconnect: false),
      );
      if (!identical(_request, request)) return;
      if (document.json case {
        'status': 'ok',
        'data': {'logs': final List rows},
      }) {
        _loadHistory(rows, beforeSubscribe: beforeSubscribe);
        _historyProblem = null;
      } else {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
    } on AstrBotApiException catch (error) {
      if (identical(_request, request)) _historyProblem = error.problem;
    } finally {
      if (identical(_request, request)) {
        _historyLoading = false;
        notifyListeners();
      }
    }
  }

  void _loadHistory(List<Object?> rows, {required bool beforeSubscribe}) {
    double? newest;
    for (final row in rows) {
      final key = _read(row);
      if (key == null) continue;
      _add(key);
      if (newest == null || key.timestamp > newest) newest = key.timestamp;
    }
    final previous = double.tryParse(_cursor ?? '');
    // A restarted server can have an empty cache or an earlier clock.
    if (beforeSubscribe &&
        (newest == null || previous == null || newest < previous)) {
      _cursor = newest?.toString();
    }
  }

  void _receive(CancelToken request, DashboardSseEvent event) {
    if (!identical(_request, request)) return;
    Object? data;
    try {
      data = event.decodeJson();
    } on AstrBotApiException {
      _liveProblem = AstrBotApiProblem.invalidResponse;
      _schedulePublish();
      return;
    }
    if (data is Map && data['type'] == 'trace') return;
    final key = _read(data);
    if (key == null) return;
    _liveProblem = null;
    final timestamp = double.tryParse(event.id ?? '');
    if (timestamp != null &&
        timestamp.isFinite &&
        timestamp >= (double.tryParse(_cursor ?? '') ?? 0)) {
      _cursor = event.id;
    }
    _add(key);
    _schedulePublish();
  }

  void _interrupted(CancelToken request, [Object? error]) {
    if (!identical(_request, request)) return;
    _stop();
    final problem = error is AstrBotApiException
        ? error.problem
        : AstrBotApiProblem.unavailable;
    _connection = LogConnection.interrupted;
    _liveProblem = problem;
    if (problem == AstrBotApiProblem.unavailable) {
      final delay = Duration(seconds: 1 << _retries);
      if (_retries < 5) _retries++;
      _retry = Timer(delay, () {
        unawaited(_connect());
      });
    }
    notifyListeners();
  }

  void _schedulePublish() {
    _publish ??= Timer(const Duration(milliseconds: 100), () {
      _publish = null;
      notifyListeners();
    });
  }

  static _LogKey? _read(Object? value) {
    if (value
        case {
          'time': final num timestamp,
          'level': final String level,
          'data': final String data,
        }
        when timestamp >= 0 && timestamp < 8.64e12) {
      return (
        timestamp: timestamp.toDouble(),
        level: level.toUpperCase(),
        message: data.replaceAll(_ansi, ''),
      );
    }
    return null;
  }

  void _add(_LogKey key) {
    if (_entries.containsKey(key)) return;
    final bytes = _payloadSize(key);
    if (bytes > _maxPayloadBytes) {
      _hasOversizedEntries = true;
      return;
    }
    _entries[key] = DashboardLog(
      id: _nextId++,
      at: DateTime.fromMicrosecondsSinceEpoch(
        (key.timestamp * 1000000).round(),
      ),
      level: key.level,
      message: key.message,
    );
    _snapshot = null;
    _payloadBytes += bytes;
    while (_entries.length > _maxEntries || _payloadBytes > _maxPayloadBytes) {
      final oldest = _entries.firstKey()!;
      _entries.remove(oldest);
      _payloadBytes -= _payloadSize(oldest);
    }
  }

  // Allow for two bytes per UTF-16 code unit. The entry cap bounds metadata.
  static int _payloadSize(_LogKey key) =>
      2 * (key.message.length + key.level.length);

  void _stop() {
    final request = _request;
    _request = null;
    request?.cancel();
    // A closed request can report its cancellation while the stream unwinds.
    unawaited(_subscription?.cancel().onError<AstrBotApiException>((_, _) {}));
    _subscription = null;
    _retry?.cancel();
    _retry = null;
    _publish?.cancel();
    _publish = null;
    _stable?.cancel();
    _stable = null;
    _historyLoading = false;
  }

  @override
  void dispose() {
    _stop();
    _entries.clear();
    _snapshot = null;
    super.dispose();
  }
}
