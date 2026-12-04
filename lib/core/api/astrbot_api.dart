// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import '../../services/dashboard_auth.dart';
import 'dashboard_network.dart';
import 'dashboard_protocol.dart';

export 'dashboard_protocol.dart';

typedef DashboardPoint = ({DateTime at, int value});
typedef DashboardUsage = ({int? messages, int? tokens, int? activeSessions});
typedef DashboardService = ({String name, String? detail, String status});

class AstrBotOverview {
  const AstrBotOverview({
    required this.today,
    required this.yesterday,
    required this.fetchedAt,
    required this.startedAt,
    required this.messageSeries,
    required this.tokenSeries,
    required this.platforms,
    required this.providers,
    required this.plugins,
  });

  final DashboardUsage today;
  final DashboardUsage yesterday;
  final DateTime fetchedAt;
  final DateTime? startedAt;
  final List<int> messageSeries;
  final List<int> tokenSeries;
  final List<DashboardService>? platforms;
  final List<DashboardService>? providers;
  final List<DashboardService>? plugins;
}

/// Compatibility entry point for the existing native business pages.
class AstrBotApi {
  AstrBotApi(this._network, this._auth);

  final DashboardNetwork _network;
  final DashboardAuth _auth;

  Future<Object?> request(
    String path, {
    DashboardMethod method = DashboardMethod.get,
    Map<String, String>? query,
    Map<String, Object?>? body,
    bool retryOnReconnect = true,
  }) async => _network.read(
    _network.requireChannel(_auth.instanceId),
    path,
    method: method,
    query: query,
    body: body,
    authorization: _auth.authorization,
    retryOnReconnect: retryOnReconnect,
  );

  Future<AstrBotOverview> fetchOverview() async {
    final channel = _network.requireChannel(_auth.instanceId);
    final authorization = _auth.authorization;
    Future<Object?> read(String path, {Map<String, String>? query}) => _network
        .read(channel, path, query: query, authorization: authorization);

    Future<Object?> optional(String path, {Map<String, String>? query}) async {
      try {
        return await read(path, query: query);
      } on AstrBotApiException {
        return null;
      }
    }

    final [
      stat,
      start,
      tokens,
      platforms,
      providers,
      plugins,
    ] = await Future.wait([
      read('/stats', query: {'sections': 'daily_usage,messages'}),
      optional('/stats/start-time'),
      optional('/stats/provider-tokens', query: {'days': '1'}),
      optional('/bots/stats'),
      optional('/providers'),
      optional('/plugins'),
    ]);
    if (!authorization.isCurrent() ||
        _network.requireChannel(_auth.instanceId) != channel) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final stats = _asObject(stat);
    final daily = _asObject(stats['daily_usage']);
    final today = _usage(daily['today']);
    final startSeconds = _count(_objectOrEmpty(start)['start_time']);
    final now = DateTime.now();
    final startedAt =
        startSeconds != null &&
            startSeconds > 0 &&
            startSeconds <= now.millisecondsSinceEpoch ~/ 1000
        ? DateTime.fromMillisecondsSinceEpoch(startSeconds * 1000, isUtc: true)
        : null;
    return AstrBotOverview(
      today: today,
      yesterday: _usage(daily['yesterday']),
      fetchedAt: now,
      startedAt: startedAt,
      messageSeries: _series(stats['message_time_series']),
      tokenSeries: _series(
        _objectOrEmpty(_objectOrEmpty(tokens)['trend'])['total_series'],
      ),
      platforms: _services(
        _objectOrEmpty(platforms)['platforms'],
        (row) => (
          name: _label(row['id']) ?? _label(row['display_name']) ?? '未命名平台',
          detail: _label(row['display_name']) ?? _label(row['type']),
          status: switch (row['status']) {
            'running' => '运行中',
            'error' => '异常',
            'pending' => '待启动',
            'stopped' => '已停止',
            _ => '状态未知',
          },
        ),
      ),
      providers: _services(
        _objectOrEmpty(providers)['providers'],
        (row) => (
          name: _label(row['id']) ?? '未命名提供商',
          detail: _label(row['model']),
          status: _enabled(row['enable']),
        ),
      ),
      plugins: _services(
        plugins,
        (row) => (
          name: _label(row['display_name']) ?? _label(row['name']) ?? '未命名插件',
          detail: _label(row['version']),
          status: _enabled(row['activated']),
        ),
      ),
    );
  }

  Future<List<DashboardPoint>> fetchTrend({
    required bool tokens,
    required bool weekly,
  }) async {
    final data = _asObject(
      await (tokens
          ? request(
              '/stats/provider-tokens',
              query: {'days': weekly ? '7' : '1'},
            )
          : request(
              '/stats',
              query: {
                'sections': 'messages',
                'offset_sec': weekly ? '604800' : '86400',
              },
            )),
    );
    final series = tokens
        ? _objectOrEmpty(data['trend'])['total_series']
        : data['message_time_series'];
    if (series is! List) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    return [
      for (final point in series)
        if (point case [int timestamp, int value]
            when timestamp >= 0 && value >= 0)
          (
            at: DateTime.fromMillisecondsSinceEpoch(
              tokens ? timestamp : timestamp * 1000,
              isUtc: true,
            ),
            value: value,
          ),
    ];
  }

  Stream<Map<String, dynamic>> chatStream(
    String path,
    Map<String, Object?> body,
  ) => _network.stream(
    _network.requireChannel(_auth.instanceId),
    path,
    method: DashboardMethod.post,
    authorization: _auth.authorization,
    body: body,
    decode: _decodeChat,
  );

  Stream<Map<String, dynamic>> _decodeChat(
    Stream<List<int>> bytes,
    int status,
    String? mime,
  ) async* {
    if (mime != 'text/event-stream') {
      await DashboardNetwork.readEnvelope(bytes, status);
      throw const AstrBotApiException(AstrBotApiProblem.rejected);
    }
    final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());
    final frame = StringBuffer();
    await for (final line in lines) {
      if (line.isEmpty && frame.isNotEmpty) {
        yield _asObject(jsonDecode(frame.toString()));
        frame.clear();
      } else if (line.startsWith('data:')) {
        if (frame.isNotEmpty) frame.writeln();
        final data = line.substring(5);
        frame.write(data.startsWith(' ') ? data.substring(1) : data);
        if (frame.length > DashboardNetwork.maxResponseSize) {
          throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
        }
      }
    }
    if (frame.isNotEmpty) yield _asObject(jsonDecode(frame.toString()));
  }
}

Map<String, dynamic> _asObject(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

Map<String, dynamic> _objectOrEmpty(Object? value) =>
    value is Map<String, dynamic> ? value : const {};

int? _count(Object? value) => value is int && value >= 0 ? value : null;

String? _label(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

DashboardUsage _usage(Object? value) {
  final fields = _objectOrEmpty(value);
  return (
    messages: _count(fields['messages']),
    tokens: _count(fields['tokens']),
    activeSessions: _count(fields['active_sessions']),
  );
}

List<int> _series(Object? value) => [
  if (value is List)
    for (final point in value)
      if (point case [int _, int count] when count >= 0) count,
];

List<DashboardService>? _services(
  Object? value,
  DashboardService Function(Map<String, dynamic>) parse,
) => value is List
    ? value.whereType<Map<String, dynamic>>().map(parse).toList()
    : null;

String _enabled(Object? enabled) => switch (enabled) {
  true => '已启用',
  false => '已停用',
  _ => '状态未知',
};
