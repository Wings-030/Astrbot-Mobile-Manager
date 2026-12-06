// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../services/connection_controller.dart';
import 'dashboard_protocol.dart';
import 'direct_connection.dart';

typedef DashboardAuthorization = ({
  String token,
  bool Function() isCurrent,
  void Function() expire,
});

class DashboardCredentials {
  const DashboardCredentials({this.dashboard, this.developerKey});

  final DashboardAuthorization? dashboard;
  final String? developerKey;

  bool get isCurrent => dashboard?.isCurrent() ?? true;

  Map<String, String> get headers => {
    if (dashboard case final session?)
      'Authorization': 'Bearer ${session.token}',
    if (developerKey case final key?) 'X-API-Key': key,
  };
}

class DashboardResponse {
  const DashboardResponse(this.bytes, this.status, this.headers);

  final Stream<List<int>> bytes;
  final int status;
  final Headers headers;

  String? get mime =>
      headers.value('content-type')?.split(';').first.trim().toLowerCase();
  bool get isJson =>
      mime == 'application/json' || (mime?.endsWith('+json') ?? false);
}

class DashboardNetwork {
  DashboardNetwork(this.connection) {
    connection.addListener(_channelChanged);
    _channelChanged();
  }

  static const _timeout = Duration(seconds: 12);
  static const transferTimeout = Duration(minutes: 5);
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
    DashboardCredentials credentials = const DashboardCredentials(),
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    CancelToken? cancellation,
    bool rawJson = false,
    bool retryOnReconnect = false,
    bool trackOutcome = false,
  }) async {
    Future<Object?> send(ConnectionChannel selected) {
      Future<Object?> request() => exchange(
        selected,
        path,
        method: method,
        credentials: credentials,
        query: query,
        headers: headers,
        body: body,
        contentType: contentType,
        cancellation: cancellation,
        trackOutcome: trackOutcome,
        receiveTimeout: body is FormData ? transferTimeout : _timeout,
        decode: (response) async* {
          yield await readJson(
            response,
            envelope: !rawJson,
            login: _isLogin(path),
          );
        },
      ).single;
      if (method != DashboardMethod.get) return request();
      final pool = _pool;
      if (pool == null || pool.channel != selected) throw _unavailable;
      final key = cancellation != null || body != null
          ? null
          : jsonEncode([
              _requestUri(selected.address, path, query).toString(),
              rawJson,
              credentials.headers,
              headers,
            ]);
      return pool.read(key, request);
    }

    final intent = connection.connectionIntent;
    try {
      return await send(channel);
    } on AstrBotApiException catch (error) {
      if (error.problem != AstrBotApiProblem.unavailable ||
          !retryOnReconnect ||
          method != DashboardMethod.get ||
          channel == connection.channel ||
          cancellation?.isCancelled == true) {
        rethrow;
      }
      final replacement = await _waitForChannel(
        channel,
        intent,
        credentials,
        cancellation,
      );
      return send(replacement);
    }
  }

  Future<ConnectionChannel> _waitForChannel(
    ConnectionChannel previous,
    int intent,
    DashboardCredentials credentials,
    CancelToken? cancellation,
  ) async {
    final next = Completer<ConnectionChannel>();
    void check() {
      if (next.isCompleted) return;
      if (_disposed ||
          !connection.connectionRequested ||
          connection.connectionIntent != intent ||
          connection.profile?.instanceId != previous.instanceId ||
          connection.phase == ConnectionPhase.error ||
          !credentials.isCurrent ||
          cancellation?.isCancelled == true) {
        next.completeError(_unavailable);
      } else if (_pool?.channel case final channel? when channel != previous) {
        next.complete(channel);
      }
    }

    _waiters.add(check);
    try {
      check();
      return await Future.any([
        next.future,
        if (cancellation != null)
          cancellation.whenCancel.then<ConnectionChannel>(
            (_) => throw _unavailable,
          ),
      ]).timeout(_reconnectTimeout, onTimeout: () => throw _unavailable);
    } finally {
      _waiters.remove(check);
    }
  }

  Stream<T> exchange<T>(
    ConnectionChannel channel,
    String path, {
    required DashboardMethod method,
    required Stream<T> Function(DashboardResponse) decode,
    DashboardCredentials credentials = const DashboardCredentials(),
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    String accept = 'application/json',
    Duration receiveTimeout = _timeout,
    Duration? handshakeTimeout,
    CancelToken? cancellation,
    bool trackOutcome = false,
  }) async* {
    final pool = _pool;
    if (pool == null ||
        pool.channel != channel ||
        (method == DashboardMethod.get && !connection.foreground)) {
      throw _unavailable;
    }
    void ensureCurrent() {
      if (!identical(_pool, pool) ||
          !credentials.isCurrent ||
          cancellation?.isCancelled == true) {
        throw _unavailable;
      }
    }

    ensureCurrent();
    final cancel = CancelToken();
    void Function()? cancelRequest = cancel.cancel;
    if (cancellation != null) {
      unawaited(
        cancellation.whenCancel.then<void>((_) => cancelRequest?.call()),
      );
    }
    pool.pending.add(cancel);
    final uncertain = trackOutcome
        ? const AstrBotApiException(AstrBotApiProblem.resultUnknown)
        : _unavailable;
    try {
      final pendingResponse = pool.dio.requestUri<ResponseBody>(
        _requestUri(channel.address, path, query),
        data: body,
        cancelToken: cancel,
        options: Options(
          method: method.name.toUpperCase(),
          receiveTimeout: receiveTimeout,
          sendTimeout: body is FormData || body is Stream
              ? transferTimeout
              : _timeout,
          contentType: body == null || body is FormData ? null : contentType,
          headers: {
            ..._safeHeaders(headers),
            HttpHeaders.acceptHeader: accept,
            ...credentials.headers,
          },
        ),
      );
      final response = await (handshakeTimeout == null
          ? pendingResponse
          : pendingResponse.timeout(handshakeTimeout));
      ensureCurrent();
      final result = DashboardResponse(
        response.data!.stream,
        response.statusCode!,
        response.headers,
      );
      await _checkStatus(
        result,
        credentials,
        login: _isLogin(path),
        expectsJson: accept == 'application/json',
        configurationSave:
            method == DashboardMethod.put &&
            (path == '/api/v1/system-config' ||
                path.startsWith('/api/v1/config-profiles/')),
      );
      ensureCurrent();
      await for (final value in decode(result)) {
        ensureCurrent();
        yield value;
      }
      ensureCurrent();
    } on AstrBotApiException catch (error) {
      if (trackOutcome &&
          (error.problem == AstrBotApiProblem.unavailable ||
              error.problem == AstrBotApiProblem.invalidResponse)) {
        throw AstrBotApiException(
          uncertain.problem,
          httpStatus: error.httpStatus,
        );
      }
      rethrow;
    } on DioException {
      throw uncertain;
    } on IOException {
      throw uncertain;
    } on TimeoutException {
      throw uncertain;
    } on FormatException {
      if (trackOutcome) throw uncertain;
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    } finally {
      cancelRequest = null;
      pool.pending.remove(cancel);
      if (!cancel.isCancelled) cancel.cancel();
    }
  }

  static Future<void> _checkStatus(
    DashboardResponse response,
    DashboardCredentials credentials, {
    required bool login,
    bool expectsJson = false,
    bool configurationSave = false,
  }) async {
    final status = response.status;
    if (status >= 200 && status < 300 || (login && status == 401)) return;
    final error = switch (status) {
      401 when credentials.dashboard != null => AstrBotApiProblem.expired,
      401 => AstrBotApiProblem.unauthorized,
      403 => AstrBotApiProblem.denied,
      404 => AstrBotApiProblem.notFound,
      405 || >= 300 && < 400 => AstrBotApiProblem.unsupported,
      >= 500 => AstrBotApiProblem.unavailable,
      _ => AstrBotApiProblem.rejected,
    };
    Object? details;
    if (response.isJson &&
        ({400, 404, 409, 422}.contains(status) ||
            configurationSave && status == 401)) {
      try {
        details = jsonDecode(
          utf8.decode(await readBytes(response.bytes.timeout(_timeout))),
        );
      } on FormatException {
        // The HTTP error still applies if the server sent malformed details.
      } on AstrBotApiException {
        // The HTTP error still applies if the details exceed the size limit.
      } on TimeoutException {
        // The HTTP status remains available if the error body stalls.
      }
    }
    if (details case {'data': {'totp_required': true}}
        when configurationSave && status == 401) {
      throw AstrBotApiException(
        AstrBotApiProblem.verificationRequired,
        httpStatus: status,
      );
    }
    if (error == AstrBotApiProblem.expired) credentials.dashboard!.expire();
    final missingRoute =
        error == AstrBotApiProblem.notFound &&
        (expectsJson && response.mime == 'text/html' ||
            details is Map &&
                (details['message'] == 'Not Found' ||
                    details['detail'] == 'Not Found'));
    throw AstrBotApiException(
      missingRoute ? AstrBotApiProblem.unsupported : error,
      httpStatus: status,
      data: details,
    );
  }

  static Map<String, String> _safeHeaders(Map<String, String> headers) {
    const transportHeaders = {
      'authorization',
      'x-api-key',
      'cookie',
      'host',
      'connection',
      'content-length',
      'content-type',
      'transfer-encoding',
      'proxy-authorization',
      'upgrade',
      'expect',
    };
    return {
      for (final header in headers.entries)
        if (!transportHeaders.contains(header.key.toLowerCase()))
          header.key: header.value,
    };
  }

  static bool _isLogin(String path) =>
      path == '/api/v1/auth/login' || path == '/api/auth/login';

  static Uri _requestUri(Uri origin, String path, Map<String, Object?> query) {
    final relative = Uri.tryParse(path);
    final resolved = relative == null ? null : origin.resolveUri(relative);
    final allowedPath =
        RegExp(r'^/api/(v1|stat|auth|update)/').hasMatch(path) ||
        const {'/api/log-history', '/api/live-log'}.contains(path);
    if (!const {'http', 'https'}.contains(origin.scheme) ||
        origin.host.isEmpty ||
        origin.authority.contains('@') ||
        relative == null ||
        relative.hasAuthority ||
        relative.hasScheme ||
        relative.hasQuery ||
        relative.hasFragment ||
        !allowedPath ||
        relative.pathSegments
            .expand((part) => part.split('/'))
            .any(
              (part) => part == '.' || part == '..' || part.contains('\\'),
            ) ||
        resolved?.origin != origin.origin ||
        resolved?.path != relative.path) {
      throw const AstrBotApiException(AstrBotApiProblem.unsupported);
    }
    // Resolve the already encoded path once. replace(path:) would re-encode it.
    return resolved!.replace(
      queryParameters: {
        for (final entry in query.entries)
          if (entry.value != null)
            entry.key: switch (entry.value) {
              final Iterable<Object?> values =>
                values.map((value) => value.toString()).toList(),
              final value => value.toString(),
            },
      },
    );
  }

  static Future<List<int>> readBytes(Stream<List<int>> source) async {
    final bytes = <int>[];
    await for (final part in source) {
      if (bytes.length + part.length > maxResponseSize) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      bytes.addAll(part);
    }
    return bytes;
  }

  static Future<Object?> readJson(
    DashboardResponse response, {
    bool envelope = true,
    bool login = false,
  }) async {
    if (response.mime == 'text/html') {
      throw const AstrBotApiException(AstrBotApiProblem.unsupported);
    }
    final value = jsonDecode(utf8.decode(await readBytes(response.bytes)));
    return decodeJson(value, response.status, envelope: envelope, login: login);
  }

  static Object? decodeJson(
    Object? value,
    int status, {
    bool envelope = true,
    bool login = false,
  }) {
    if (value is Map<String, dynamic>) {
      if (value['status'] == 'ok' && status >= 200 && status < 300 && envelope)
        return value['data'];
      if (value['status'] == 'error' &&
          !envelope &&
          value.containsKey('message')) {
        throw AstrBotApiException(
          AstrBotApiProblem.rejected,
          httpStatus: status,
          data: value['data'],
        );
      }
    }
    if (!envelope) return value;
    if (value is! Map<String, dynamic>) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    final data = value['data'];
    if (login) {
      throw AstrBotApiException(
        data is Map && data['totp_required'] == true
            ? AstrBotApiProblem.verificationRequired
            : AstrBotApiProblem.loginRejected,
        httpStatus: status,
      );
    }
    throw AstrBotApiException(
      value['status'] == 'error'
          ? AstrBotApiProblem.rejected
          : AstrBotApiProblem.invalidResponse,
      httpStatus: status,
      data: data,
    );
  }

  Future<DashboardWebSocket> openSocket(
    ConnectionChannel channel,
    String path, {
    required DashboardCredentials credentials,
    required bool tokenInQuery,
    CancelToken? cancellation,
  }) async {
    final pool = _pool;
    if (pool == null || pool.channel != channel) throw _unavailable;
    bool current() =>
        identical(_pool, pool) &&
        credentials.isCurrent &&
        cancellation?.isCancelled != true;
    if (!current()) throw _unavailable;
    final url = _requestUri(channel.address, path, {
      if (tokenInQuery) 'token': credentials.dashboard!.token,
    });
    final client = dashboardHttpClient(
      channel.address,
      certificateFingerprint: channel.certificateFingerprint,
    );
    client.connectionTimeout = _timeout;
    Socket? upgraded;
    void close() {
      client.close(force: true);
      upgraded?.destroy();
    }

    pool.sockets.add(close);
    void Function()? cancelSocket = close;
    if (cancellation != null) {
      unawaited(
        cancellation.whenCancel.then<void>((_) => cancelSocket?.call()),
      );
    }
    void release() {
      pool.sockets.remove(close);
      cancelSocket = null;
      close();
    }

    try {
      final random = Random.secure();
      final nonce = base64Encode(
        List<int>.generate(16, (_) => random.nextInt(256)),
      );
      final request = await client.getUrl(url).timeout(_timeout);
      request.followRedirects = false;
      request.headers
        ..set('Connection', 'Upgrade')
        ..set('Upgrade', 'websocket')
        ..set('Sec-WebSocket-Version', '13')
        ..set('Sec-WebSocket-Key', nonce);
      if (!tokenInQuery) credentials.headers.forEach(request.headers.set);
      final response = await request.close().timeout(_timeout);
      if (!current()) throw _unavailable;
      if (response.statusCode != 101) {
        final headers = Headers();
        response.headers.forEach(headers.set);
        await _checkStatus(
          DashboardResponse(response, response.statusCode, headers),
          tokenInQuery ? const DashboardCredentials() : credentials,
          login: false,
        );
        throw const AstrBotApiException(AstrBotApiProblem.unsupported);
      }
      final accept = sha1.convert(
        ascii.encode('${nonce}258EAFA5-E914-47DA-95CA-C5AB0DC85B11'),
      );
      if (response.headers.value('upgrade')?.toLowerCase() != 'websocket' ||
          response.headers
                  .value('connection')
                  ?.toLowerCase()
                  .split(',')
                  .map((s) => s.trim())
                  .contains('upgrade') !=
              true ||
          response.headers.value('sec-websocket-accept') !=
              base64Encode(accept.bytes)) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      final transport = await response.detachSocket();
      if (!current()) {
        transport.destroy();
        throw _unavailable;
      }
      upgraded = transport;
      final connected = WebSocket.fromUpgradedSocket(
        transport,
        serverSide: false,
      );
      return DashboardWebSocket._(connected, credentials, current, release);
    } on AstrBotApiException {
      release();
      rethrow;
    } on Exception {
      release();
      throw _unavailable;
    }
  }
}

class DashboardWebSocket {
  DashboardWebSocket._(
    this._socket,
    this._credentials,
    this._current,
    this._release,
  );

  final WebSocket _socket;
  final DashboardCredentials _credentials;
  final bool Function() _current;
  final void Function() _release;

  void send(Map<String, Object?> value) {
    if (!_current() || _socket.readyState != WebSocket.open)
      throw DashboardNetwork._unavailable;
    _socket.add(jsonEncode(value));
  }

  Stream<Map<String, dynamic>> get messages async* {
    try {
      await for (final message in _socket) {
        if (!_current()) throw DashboardNetwork._unavailable;
        final value = message is String ? jsonDecode(message) : null;
        if (value is! Map<String, dynamic>)
          throw const FormatException('Expected WebSocket JSON object.');
        yield value;
      }
      if (!_current()) throw DashboardNetwork._unavailable;
      if (_socket.closeCode == WebSocketStatus.policyViolation) {
        if (_credentials.dashboard case final session?
            when {
              'Token expired',
              'Invalid token',
            }.contains(_socket.closeReason)) {
          session.expire();
          throw const AstrBotApiException(AstrBotApiProblem.expired);
        }
        throw const AstrBotApiException(AstrBotApiProblem.unauthorized);
      }
      if (_socket.closeCode != WebSocketStatus.normalClosure)
        throw DashboardNetwork._unavailable;
    } on FormatException {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    } on IOException {
      throw DashboardNetwork._unavailable;
    } finally {
      _release();
    }
  }

  Future<void> close() async {
    try {
      await _socket.close(WebSocketStatus.normalClosure);
    } finally {
      _release();
    }
  }
}

class _ChannelPool {
  _ChannelPool(this.channel);

  final ConnectionChannel channel;
  final pending = <CancelToken>{};
  final sockets = <void Function()>{};
  final _reads = <String, Future<Object?>>{};
  final _waiting = Queue<Completer<void>>();
  int _activeReads = 0;
  bool _closed = false;
  late final dio =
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
          createHttpClient: () => dashboardHttpClient(
            channel.address,
            certificateFingerprint: channel.certificateFingerprint,
          ),
        );

  Future<Object?> read(String? key, Future<Object?> Function() request) {
    Future<Object?> bounded() async {
      if (_activeReads >= 4) {
        final ready = Completer<void>();
        _waiting.addLast(ready);
        await ready.future;
      } else {
        _activeReads++;
      }
      try {
        if (_closed) throw DashboardNetwork._unavailable;
        return await request();
      } finally {
        if (_waiting.isEmpty) {
          _activeReads--;
        } else {
          _waiting.removeFirst().complete();
        }
      }
    }

    if (key == null) return bounded();
    return _reads.putIfAbsent(
      key,
      () => bounded().whenComplete(() {
        _reads.remove(key);
      }),
    );
  }

  void close() {
    _closed = true;
    while (_waiting.isNotEmpty) {
      _waiting.removeFirst().completeError(DashboardNetwork._unavailable);
    }
    for (final token in pending) {
      token.cancel();
    }
    for (final close in sockets.toList()) {
      close();
    }
    dio.close(force: true);
  }
}
