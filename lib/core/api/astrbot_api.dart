// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum AstrBotApiProblem {
  unavailable('无法访问 AstrBot，请检查 SSH 和面板连接后重试。'),
  unsupported('服务器未提供所需的 AstrBot v1 接口，请核对服务端版本。'),
  invalidResponse('AstrBot 返回了无法识别的数据。'),
  expired('面板登录已失效，请重新登录。'),
  denied('面板拒绝了请求，请在 WebUI 检查账号状态与权限。'),
  setupRequired('请先在 WebUI 完成面板初始化或密码升级。'),
  verificationRequired('请输入验证器中的动态验证码。'),
  loginRejected('登录失败，请核对用户名、密码和验证码。'),
  rejected('AstrBot 未能完成这次请求，请重试。');

  const AstrBotApiProblem(this.message);
  final String message;
}

class AstrBotApiException implements Exception {
  const AstrBotApiException(this.problem);
  final AstrBotApiProblem problem;
}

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

/// The origin belongs to the active local SSH forward. A session is scoped to
/// this client and its bearer token is kept in memory.
class AstrBotApi {
  AstrBotApi(this._origin) {
    if (_origin.scheme != 'http' ||
        _origin.host != '127.0.0.1' ||
        !_origin.hasPort ||
        _origin.userInfo.isNotEmpty) {
      throw ArgumentError('Expected the IPv4 loopback SSH origin');
    }
  }

  static const _timeout = Duration(seconds: 12);
  static const _maxResponseSize = 8 * 1024 * 1024;
  final Uri _origin;
  late final HttpClient _http = HttpClient()
    ..connectionTimeout = _timeout
    ..findProxy = (_) => 'DIRECT';
  String? _token;
  bool _closed = false;

  bool get signedIn => _token != null;

  Future<void> signIn({
    required String username,
    required String password,
    String? code,
  }) async {
    final setup = _asObject(await _read('/auth/setup-status'));
    if (setup['setup_required'] == true ||
        setup['password_upgrade_required'] == true) {
      throw const AstrBotApiException(AstrBotApiProblem.setupRequired);
    }
    final data = _asObject(
      await _read(
        '/auth/login',
        body: {'username': username, 'password': password, 'code': ?code},
      ),
    );
    if (data['password_upgrade_required'] == true) {
      throw const AstrBotApiException(AstrBotApiProblem.setupRequired);
    }
    final token = data['token'];
    if (token is! String || token.isEmpty || RegExp(r'\s').hasMatch(token)) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    if (!_closed) _token = token;
  }

  void clearSession() => _token = null;

  void close() {
    if (_closed) return;
    _closed = true;
    clearSession();
    _http.close(force: true);
  }

  Future<AstrBotOverview> fetchOverview() async {
    if (!signedIn) {
      throw const AstrBotApiException(AstrBotApiProblem.expired);
    }
    final [
      stat,
      start,
      tokens,
      platforms,
      providers,
      plugins,
    ] = await Future.wait([
      _read('/stats', query: {'sections': 'daily_usage,messages'}),
      _optional('/stats/start-time'),
      _optional('/stats/provider-tokens', query: {'days': '1'}),
      _optional('/bots/stats'),
      _optional('/providers'),
      _optional('/plugins'),
    ]);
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

  Future<Object?> _optional(String path, {Map<String, String>? query}) async {
    try {
      return await _read(path, query: query);
    } on AstrBotApiException {
      return null;
    }
  }

  Future<Object?> _read(
    String path, {
    Map<String, String>? query,
    Map<String, String>? body,
  }) async {
    if (_closed) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final uri = _origin.replace(path: '/api/v1$path', queryParameters: query);
    try {
      final request = await _http
          .openUrl(body == null ? 'GET' : 'POST', uri)
          .timeout(_timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (_token case final String token) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(_timeout);
      final status = response.statusCode;
      final bytes = <int>[];
      await for (final part in response.timeout(_timeout)) {
        if (bytes.length + part.length > _maxResponseSize) {
          throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
        }
        bytes.addAll(part);
      }
      if (status == 404 || status == 405 || status >= 300 && status < 400) {
        throw const AstrBotApiException(AstrBotApiProblem.unsupported);
      }
      if (status >= 500) {
        throw const AstrBotApiException(AstrBotApiProblem.unavailable);
      }
      if (status == 403) {
        throw const AstrBotApiException(AstrBotApiProblem.denied);
      }
      if (status == 401 && body == null) {
        throw const AstrBotApiException(AstrBotApiProblem.expired);
      }
      if (response.headers.contentType?.mimeType == 'text/html') {
        throw const AstrBotApiException(AstrBotApiProblem.unsupported);
      }
      final envelope = _asObject(jsonDecode(utf8.decode(bytes)));
      if (envelope['status'] == 'ok' && status >= 200 && status < 300) {
        return envelope['data'];
      }
      if (body != null) {
        final problem =
            _objectOrEmpty(envelope['data'])['totp_required'] == true
            ? AstrBotApiProblem.verificationRequired
            : AstrBotApiProblem.loginRejected;
        throw AstrBotApiException(problem);
      }
      throw const AstrBotApiException(AstrBotApiProblem.rejected);
    } on FormatException {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    } on IOException {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    } on TimeoutException {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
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
