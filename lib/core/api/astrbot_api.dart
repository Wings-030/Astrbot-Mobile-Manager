// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../services/dashboard_auth.dart';
import 'astrbot_sdk.dart';
import 'dashboard_network.dart';
import 'dashboard_resources.dart';

export 'astrbot_sdk.dart';
export 'dashboard_resources.dart';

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
    this.hostResources,
    this.processResources,
  });

  final DashboardUsage today;
  final DashboardUsage yesterday;
  final DateTime fetchedAt;
  final DateTime? startedAt;
  final List<int> messageSeries;
  final List<int>? tokenSeries;
  final List<DashboardService>? platforms;
  final List<DashboardService>? providers;
  final List<DashboardService>? plugins;
  final HostResources? hostResources;
  final ProcessResources? processResources;
}

/// Compatibility entry point for the existing native business pages.
class AstrBotApi {
  AstrBotApi(this._network, this._auth);

  final DashboardNetwork _network;
  final DashboardAuth _auth;

  AstrBotSdk get sdk => _auth.sdk;

  AstrBotSdk get verifiedSdk {
    if (!_auth.verifiedOnChannel) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final channel = _network.requireChannel(_auth.instanceId);
    final authorization = _auth.authorization;
    return AstrBotSdk(
      _network,
      _auth.instanceId,
      channel: channel,
      authorization: () => authorization,
      serverVersion: () => _auth.serverVersion,
    );
  }

  Future<GetVersionData> readVersion() => _auth.readVersion();

  Future<AstrBotOverview> fetchOverview() async {
    final channel = _network.requireChannel(_auth.instanceId);
    final authorization = _auth.authorization;
    final sdk = AstrBotSdk(
      _network,
      _auth.instanceId,
      channel: channel,
      authorization: () => authorization,
    );

    Future<Object?> optional(Future<Object?> request) async {
      try {
        return await request;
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
      resources,
    ] = await Future.wait([
      sdk
          .getStats(sections: 'daily_usage,messages')
          .then((data) => data.toJson()),
      optional(sdk.getStartTime()),
      optional(sdk.getProviderTokenStats(days: 1)),
      optional(sdk.listBotStats()),
      optional(sdk.listProviders()),
      optional(sdk.json(AstrBotOperation.listPlugins)),
      optional(sdk.getStats(sections: 'process,system')),
    ]);
    if (!authorization.isCurrent() ||
        _network.requireChannel(_auth.instanceId) != channel) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final stats = _asObject(stat);
    final daily = _asObject(stats['daily_usage']);
    final today = _usage(_asObject(daily['today']));
    final messageSeries = _series(stats['message_time_series']);
    if (messageSeries == null ||
        today.messages == null ||
        today.tokens == null ||
        today.activeSessions == null) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    final startSeconds = _count(_objectOrEmpty(start)['start_time']);
    final resourceStats = (resources as GetStatsData?)?.toJson();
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
      hostResources: HostResources.parse(resourceStats?['system']),
      processResources: ProcessResources.parse(resourceStats),
      messageSeries: messageSeries,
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
          ? sdk.getProviderTokenStats(days: weekly ? 7 : 1)
          : sdk
                .getStats(
                  sections: 'messages',
                  offsetSec: weekly ? 604800 : 86400,
                )
                .then((data) => data.toJson())),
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
    ChatRequest body, {
    CancelToken? cancellation,
  }) => sdk
      .sendChatMessage(
        body: body,
        options: ApiCallOptions(cancellation: cancellation),
      )
      .map((event) => _asObject(event.decodeJson()));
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

List<int>? _series(Object? value) {
  if (value is! List) return null;
  final result = <int>[];
  for (final point in value) {
    if (point case [int _, int count] when count >= 0) {
      result.add(count);
    } else {
      return null;
    }
  }
  return result;
}

List<DashboardService>? _services(
  Object? value,
  DashboardService Function(Map<String, dynamic>) parse,
) => value is List && value.every((item) => item is Map<String, dynamic>)
    ? value.cast<Map<String, dynamic>>().map(parse).toList()
    : null;

String _enabled(Object? enabled) => switch (enabled) {
  true => '已启用',
  false => '已停用',
  _ => '状态未知',
};
