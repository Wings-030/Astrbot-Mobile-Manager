// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../services/connection_controller.dart';
import 'dashboard_protocol.dart';

typedef DashboardAuthorization = ({
  String token,
  bool Function() isCurrent,
  void Function() expire,
});

class DashboardNetwork {
  DashboardNetwork(this.connection) {
    connection.addListener(_channelChanged);
    _channelChanged();
  }

  static const _timeout = Duration(seconds: 12);
  static const _reconnectTimeout = Duration(seconds: 10);
  static const maxResponseSize = 8 * 1024 * 1024;
  static const _unavailable = AstrBotApiException(
    AstrBotApiProblem.unavailable,
  );

  final ConnectionController connection;
  final _waiters = <void Function()>{};
  _ChannelPool? _pool;
  bool _disposed = false;

  ConnectionChannel requireChannel(String instanceId) {
    final channel = _pool?.channel;
    if (channel == null || channel.instanceId != instanceId) throw _unavailable;
    return channel;
  }

  void _channelChanged() {
    final channel = connection.channel;
    if (_pool?.channel != channel) _replacePool(channel);
    for (final wake in _waiters.toList()) {
      wake();
    }
  }

  void invalidateRequests(String instanceId) {
    final channel = _pool?.channel;
    if (channel?.instanceId == instanceId) _replacePool(channel);
    for (final wake in _waiters.toList()) {
      wake();
    }
  }

  void _replacePool(ConnectionChannel? channel) {
    _pool?.close();
    _pool = channel == null ? null : _ChannelPool(channel);
  }

  void dispose() {
    _disposed = true;
    connection.removeListener(_channelChanged);
    _replacePool(null);
    for (final wake in _waiters.toList()) {
      wake();
    }
  }

  Future<Object?> read(
    ConnectionChannel channel,
    String path, {
    DashboardMethod method = DashboardMethod.get,
    DashboardAuthorization? authorization,
    Map<String, String>? query,
    Map<String, Object?>? body,
    bool retryOnReconnect = false,
  }) async {
    Stream<Object?> send(ConnectionChannel selected) => _exchange(
      selected,
      path,
      method: method,
      authorization: authorization,
      query: query,
      body: body,
      accept: 'application/json',
      decode: (bytes, status, _) async* {
        yield await readEnvelope(bytes, status, login: path == '/auth/login');
      },
    );

    final intent = connection.connectionIntent;
    try {
      return await send(channel).single;
    } on AstrBotApiException catch (error) {
      if (error.problem != AstrBotApiProblem.unavailable ||
          !retryOnReconnect ||
          method != DashboardMethod.get ||
          channel == connection.channel) {
        rethrow;
      }
      final replacement = await _waitForChannel(channel, intent, authorization);
      return send(replacement).single;
    }
  }

  Stream<T> stream<T>(
    ConnectionChannel channel,
    String path, {
    required DashboardMethod method,
    required DashboardAuthorization authorization,
    Map<String, Object?>? body,
    required Stream<T> Function(
      Stream<List<int>> bytes,
      int status,
      String? mime,
    )
    decode,
  }) => _exchange(
    channel,
    path,
    method: method,
    authorization: authorization,
    body: body,
    accept: 'text/event-stream',
    receiveTimeout: const Duration(seconds: 45),
    decode: decode,
  );

  Future<ConnectionChannel> _waitForChannel(
    ConnectionChannel previous,
    int intent,
    DashboardAuthorization? authorization,
  ) async {
    final next = Completer<ConnectionChannel>();
    void check() {
      if (next.isCompleted) return;
      if (_disposed ||
          !connection.connectionRequested ||
          connection.connectionIntent != intent ||
          connection.profile?.instanceId != previous.instanceId ||
          connection.phase == ConnectionPhase.error ||
          authorization?.isCurrent() == false) {
        next.completeError(_unavailable);
      } else if (_pool?.channel case final channel? when channel != previous) {
        next.complete(channel);
      }
    }

    _waiters.add(check);
    try {
      check();
      return await next.future.timeout(
        _reconnectTimeout,
        onTimeout: () => throw _unavailable,
      );
    } finally {
      _waiters.remove(check);
    }
  }

  Stream<T> _exchange<T>(
    ConnectionChannel channel,
    String path, {
    required DashboardMethod method,
    required String accept,
    required Stream<T> Function(Stream<List<int>>, int, String?) decode,
    DashboardAuthorization? authorization,
    Map<String, String>? query,
    Map<String, Object?>? body,
    Duration receiveTimeout = _timeout,
  }) async* {
    final pool = _pool;
    if (pool == null || pool.channel != channel) throw _unavailable;
    void ensureCurrent() {
      if (!identical(_pool, pool) || authorization?.isCurrent() == false) {
        throw _unavailable;
      }
    }

    ensureCurrent();
    final cancel = CancelToken();
    pool.pending.add(cancel);
    try {
      final response = await pool.dio.requestUri<ResponseBody>(
        _requestUri(channel.address, path, query),
        data: body,
        cancelToken: cancel,
        options: Options(
          method: method.name.toUpperCase(),
          receiveTimeout: receiveTimeout,
          contentType: body == null ? null : Headers.jsonContentType,
          headers: {
            HttpHeaders.acceptHeader: accept,
            if (authorization != null)
              HttpHeaders.authorizationHeader: 'Bearer ${authorization.token}',
          },
        ),
      );
      ensureCurrent();
      final status = response.statusCode!;
      final mime = response.headers
          .value(HttpHeaders.contentTypeHeader)
          ?.split(';')
          .first
          .trim()
          .toLowerCase();
      final error = switch (status) {
        404 || 405 => AstrBotApiProblem.unsupported,
        403 => AstrBotApiProblem.denied,
        401 when path != '/auth/login' => AstrBotApiProblem.expired,
        >= 300 && < 400 => AstrBotApiProblem.unsupported,
        >= 500 => AstrBotApiProblem.unavailable,
        _ when mime == 'text/html' => AstrBotApiProblem.unsupported,
        _ => null,
      };
      if (error != null) {
        if (error == AstrBotApiProblem.expired) authorization?.expire();
        throw AstrBotApiException(error);
      }
      await for (final value in decode(response.data!.stream, status, mime)) {
        ensureCurrent();
        yield value;
      }
      ensureCurrent();
    } on DioException {
      throw _unavailable;
    } on IOException {
      throw _unavailable;
    } on TimeoutException {
      throw _unavailable;
    } on FormatException {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    } finally {
      pool.pending.remove(cancel);
      if (!cancel.isCancelled) cancel.cancel();
    }
  }

  static Uri _requestUri(Uri origin, String path, Map<String, String>? query) {
    // Keep all authenticated requests on the verified SSH loopback and v1 path.
    final relative = Uri.tryParse(path);
    if (origin.scheme != 'http' ||
        origin.host != '127.0.0.1' ||
        !origin.hasPort ||
        origin.userInfo.isNotEmpty ||
        relative == null ||
        relative.hasAuthority ||
        relative.hasScheme ||
        relative.hasQuery ||
        relative.hasFragment ||
        !path.startsWith('/') ||
        !origin.resolve('/api/v1$path').path.startsWith('/api/v1/')) {
      throw const AstrBotApiException(AstrBotApiProblem.unsupported);
    }
    return origin.replace(path: '/api/v1$path', queryParameters: query);
  }

  static Future<Object?> readEnvelope(
    Stream<List<int>> source,
    int status, {
    bool login = false,
  }) async {
    final bytes = <int>[];
    await for (final part in source) {
      if (bytes.length + part.length > maxResponseSize) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      bytes.addAll(part);
    }
    final envelope = jsonDecode(utf8.decode(bytes));
    if (envelope is! Map<String, dynamic>) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    if (envelope['status'] == 'ok' && status >= 200 && status < 300) {
      return envelope['data'];
    }
    if (login) {
      final data = envelope['data'];
      throw AstrBotApiException(
        data is Map && data['totp_required'] == true
            ? AstrBotApiProblem.verificationRequired
            : AstrBotApiProblem.loginRejected,
      );
    }
    throw const AstrBotApiException(AstrBotApiProblem.rejected);
  }
}

class _ChannelPool {
  _ChannelPool(this.channel);

  final ConnectionChannel channel;
  final pending = <CancelToken>{};
  final dio =
      Dio(
          BaseOptions(
            connectTimeout: DashboardNetwork._timeout,
            sendTimeout: DashboardNetwork._timeout,
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        )
        ..httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
        );

  void close() {
    for (final token in pending) {
      token.cancel();
    }
    dio.close(force: true);
  }
}
