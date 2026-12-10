// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert' hide json;
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../services/connection_controller.dart';
import 'dashboard_network.dart';
import 'dashboard_protocol.dart';

export 'package:dio/dio.dart' show CancelToken, MultipartFile;

export 'dashboard_network.dart' show DashboardWebSocket;
export 'dashboard_protocol.dart';

part 'generated/models.dart';
part 'generated/operations.dart';

enum ApiAuthentication {
  public,
  dashboard,
  dashboardOrDeveloper,
  optionalDashboard,
  developer,
  dashboardSocket,
  scopedToken,
}

enum ApiProtocol { json, rawJson, sse, sseOrJson, document, download, socket }

class ApiCallOptions {
  const ApiCallOptions({
    this.developerApiKey,
    this.authenticateSetup = false,
    this.cancellation,
    this.retryOnReconnect = true,
    this.trackWriteOutcome = false,
    this.onDownloadHeaders,
    this.onSseOpen,
    this.onSseComment,
  });

  final String? developerApiKey;
  final bool authenticateSetup;
  final CancelToken? cancellation;
  final bool retryOnReconnect;
  final bool trackWriteOutcome;
  final void Function()? onSseOpen;
  final void Function(String comment)? onSseComment;
  final void Function(String? mime, String? disposition, int? length)?
  onDownloadHeaders;
}

class ApiRequestBody {
  const ApiRequestBody.json(this.value) : mediaType = 'application/json';
  const ApiRequestBody.multipart(Map<String, Object?> this.value)
    : mediaType = 'multipart/form-data';
  const ApiRequestBody.binary(Uint8List this.value)
    : mediaType = 'application/octet-stream';

  final Object? value;
  final String mediaType;
}

/// An optional field whose JSON value may itself be null.
class ApiField<T> {
  const ApiField.absent() : present = false, value = null;
  const ApiField.value(T this.value) : present = true;

  final bool present;
  final T? value;
}

abstract class ApiJsonModel {
  ApiJsonModel(Map<String, dynamic> value) : _value = Map.unmodifiable(value);

  final Map<String, dynamic> _value;

  Object? operator [](String key) => _value[key];
  bool contains(String key) => _value.containsKey(key);
  Map<String, dynamic> toJson() => Map.of(_value);
}

sealed class DashboardEvent {
  const DashboardEvent();
}

final class DashboardSseEvent extends DashboardEvent {
  const DashboardSseEvent({
    required this.data,
    this.event = 'message',
    this.id,
    this.retry,
  });

  final String data;
  final String event;
  final String? id;
  final Duration? retry;

  Object? decodeJson() {
    try {
      return jsonDecode(data);
    } on FormatException {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
  }
}

final class DashboardJsonEvent extends DashboardEvent {
  const DashboardJsonEvent(this.value);
  final Object? value;
}

class DashboardDocument {
  const DashboardDocument(this.mime, this.bytes, this.json);

  final String? mime;
  final List<int> bytes;
  final Object? json;

  String get text => utf8.decode(bytes);
}

class AstrBotSdk {
  AstrBotSdk(
    this._network,
    this.instanceId, {
    required DashboardAuthorization Function() authorization,
    String? Function()? serverVersion,
    ConnectionChannel? channel,
  }) : _authorization = authorization,
       _serverVersion = serverVersion,
       _channel = channel;

  final DashboardNetwork _network;
  final String instanceId;
  final DashboardAuthorization Function() _authorization;
  final String? Function()? _serverVersion;
  final ConnectionChannel? _channel;

  ConnectionChannel get _selectedChannel {
    final channel = _channel ?? _network.requireChannel(instanceId);
    if (channel.instanceId != instanceId) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    return channel;
  }

  DashboardCredentials _credentials(
    ApiAuthentication auth,
    ApiCallOptions options,
  ) {
    if (options.developerApiKey case final key?) {
      if (auth != ApiAuthentication.developer &&
          auth != ApiAuthentication.dashboardOrDeveloper) {
        throw const AstrBotApiException(AstrBotApiProblem.denied);
      }
      if (key.trim().isEmpty || key.contains('\n') || key.contains('\r')) {
        throw const AstrBotApiException(AstrBotApiProblem.unauthorized);
      }
      return DashboardCredentials(developerKey: key.trim());
    }
    return switch (auth) {
      ApiAuthentication.public ||
      ApiAuthentication.scopedToken => const DashboardCredentials(),
      ApiAuthentication.developer => throw const AstrBotApiException(
        AstrBotApiProblem.unauthorized,
      ),
      ApiAuthentication.optionalDashboard when !options.authenticateSetup =>
        const DashboardCredentials(),
      _ => DashboardCredentials(dashboard: _authorization()),
    };
  }

  static String _path(AstrBotOperation operation, Map<String, String> path) {
    return operation.path.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final name = match[1]!;
      final value = path[name];
      if (value == null || value.isEmpty && !operation.greedy.contains(name)) {
        throw ArgumentError('Missing path parameter $name');
      }
      final parts = value.split('/');
      if (parts.any(
        (part) => part == '.' || part == '..' || part.contains('\\'),
      )) {
        throw const AstrBotApiException(AstrBotApiProblem.unsupported);
      }
      return operation.greedy.contains(name)
          ? parts.map(Uri.encodeComponent).join('/')
          : Uri.encodeComponent(value);
    });
  }

  /// The older Open API config listing has a different scope and JSON shape.
  Future<Object?> listDeveloperChatConfigs({
    ApiCallOptions options = const ApiCallOptions(),
  }) async => _network.read(
    _selectedChannel,
    '/api/v1/configs',
    credentials: _credentials(ApiAuthentication.dashboardOrDeveloper, options),
    cancellation: options.cancellation,
    retryOnReconnect: _channel == null && options.retryOnReconnect,
  );

  Future<Object?> json(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) => _read(
    operation,
    _path(operation, path),
    query,
    headers,
    body,
    contentType,
    options,
  );

  Future<Object?> _read(
    AstrBotOperation operation,
    String path,
    Map<String, Object?> query,
    Map<String, String> headers,
    Object? body,
    String? contentType,
    ApiCallOptions options,
  ) async {
    final channel = _selectedChannel;
    final credentials = _credentials(operation.auth, options);
    try {
      return await _network.read(
        channel,
        path,
        method: operation.method,
        credentials: credentials,
        query: query,
        headers: headers,
        body: _requestBody(body, contentType),
        contentType: contentType,
        cancellation: options.cancellation,
        rawJson: operation.protocol == ApiProtocol.rawJson,
        trackOutcome:
            options.trackWriteOutcome &&
            operation.method != DashboardMethod.get,
        retryOnReconnect:
            _channel == null &&
            options.retryOnReconnect &&
            operation != AstrBotOperation.createChatSession,
      );
    } on AstrBotApiException catch (error) {
      final legacy = _legacyRequests[operation];
      if (legacy != null &&
          _isMissingRoute(error) &&
          options.developerApiKey == null) {
        final legacyPath =
            operation == AstrBotOperation.setupAuth && options.authenticateSetup
            ? '/api/auth/setup-authenticated'
            : legacy.path;
        return _network.read(
          channel,
          legacyPath,
          method: legacy.method,
          credentials: credentials,
          headers: headers,
          query: {
            ...query,
            if (operation == AstrBotOperation.getUpdateProgress)
              'id': Uri.parse(path).pathSegments.last,
          },
          body: _requestBody(body, contentType),
          contentType: contentType,
          cancellation: options.cancellation,
          rawJson: operation.protocol == ApiProtocol.rawJson,
          trackOutcome:
              options.trackWriteOutcome && legacy.method != DashboardMethod.get,
        );
      }
      throw _versionError(operation, error);
    }
  }

  Stream<DashboardSseEvent> events(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) => _events(
    operation,
    path,
    query,
    headers,
    body,
    contentType,
    options,
  ).cast<DashboardSseEvent>();

  Stream<DashboardEvent> eventsOrJson(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) => _events(operation, path, query, headers, body, contentType, options);

  Stream<DashboardEvent> _events(
    AstrBotOperation operation,
    Map<String, String> path,
    Map<String, Object?> query,
    Map<String, String> headers,
    Object? body,
    String? contentType,
    ApiCallOptions options,
  ) => _exchange(
    operation,
    path,
    query,
    headers,
    body,
    contentType,
    options,
    accept: 'text/event-stream, application/json',
    receiveTimeout: Duration.zero,
    handshakeTimeout: const Duration(seconds: 45),
    decode: (response) async* {
      if (response.mime == 'text/event-stream') {
        options.onSseOpen?.call();
        yield* _parseEvents(response.bytes, onComment: options.onSseComment);
      } else if (operation.protocol == ApiProtocol.sseOrJson) {
        yield DashboardJsonEvent(
          await DashboardNetwork.readJson(response, envelope: false),
        );
      } else {
        await DashboardNetwork.readJson(response);
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
    },
  );

  Stream<List<int>> download(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) => _exchange(
    operation,
    path,
    query,
    {
      ...headers,
      if (operation == AstrBotOperation.exportLogs)
        'accept-encoding': 'identity',
    },
    body,
    contentType,
    options,
    accept: '*/*',
    receiveTimeout: DashboardNetwork.transferTimeout,
    decode: (response) async* {
      final disposition = response.headers.value('content-disposition');
      final encoding = response.headers
          .value('content-encoding')
          ?.toLowerCase();
      // The stream can be decoded by the HTTP client while the header still
      // describes the encoded response.
      final length = encoding == null || encoding == 'identity'
          ? int.tryParse(response.headers.value('content-length') ?? '')
          : null;
      if (response.isJson &&
          disposition == null &&
          (length == null || length <= DashboardNetwork.maxResponseSize)) {
        final bytes = await DashboardNetwork.readBytes(response.bytes);
        try {
          _decodeDocumentJson(bytes, response.status);
        } on FormatException {
          // A file can have a JSON extension without valid JSON content.
        }
        options.onDownloadHeaders?.call(response.mime, disposition, length);
        yield bytes;
      } else {
        options.onDownloadHeaders?.call(response.mime, disposition, length);
        yield* response.bytes;
      }
    },
  );

  Future<DashboardDocument> document(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) => _exchange(
    operation,
    path,
    query,
    headers,
    body,
    contentType,
    options,
    accept: '*/*',
    receiveTimeout: DashboardNetwork.transferTimeout,
    decode: (response) async* {
      final bytes = await DashboardNetwork.readBytes(response.bytes);
      final value = response.isJson
          ? _decodeDocumentJson(bytes, response.status)
          : null;
      yield DashboardDocument(response.mime, bytes, value);
    },
  ).single;

  Future<DashboardWebSocket> socket(
    AstrBotOperation operation, {
    ApiCallOptions options = const ApiCallOptions(),
  }) async {
    if (operation.protocol != ApiProtocol.socket)
      throw ArgumentError.value(operation);
    try {
      return await _network.openSocket(
        _selectedChannel,
        operation.path,
        credentials: _credentials(operation.auth, options),
        tokenInQuery: operation.auth == ApiAuthentication.dashboardSocket,
        cancellation: options.cancellation,
      );
    } on AstrBotApiException catch (error) {
      throw _versionError(operation, error);
    }
  }

  Stream<T> _exchange<T>(
    AstrBotOperation operation,
    Map<String, String> path,
    Map<String, Object?> query,
    Map<String, String> headers,
    Object? body,
    String? contentType,
    ApiCallOptions options, {
    required String accept,
    required Duration receiveTimeout,
    Duration? handshakeTimeout,
    required Stream<T> Function(DashboardResponse) decode,
  }) async* {
    final channel = _selectedChannel;
    final credentials =
        operation == AstrBotOperation.downloadBackup && query['token'] != null
        ? _credentials(ApiAuthentication.scopedToken, options)
        : _credentials(operation.auth, options);
    Stream<T> request(String endpoint, DashboardMethod method) =>
        _network.exchange(
          channel,
          endpoint,
          method: method,
          credentials: credentials,
          query: query,
          headers: headers,
          body: _requestBody(body, contentType),
          contentType: contentType,
          cancellation: options.cancellation,
          trackOutcome:
              options.trackWriteOutcome && method != DashboardMethod.get,
          accept: accept,
          receiveTimeout: receiveTimeout,
          handshakeTimeout: handshakeTimeout,
          decode: decode,
        );

    try {
      await for (final value in request(
        _path(operation, path),
        operation.method,
      )) {
        yield value;
      }
    } on AstrBotApiException catch (error) {
      final legacy = _legacyRequests[operation];
      if (legacy != null &&
          options.developerApiKey == null &&
          _isMissingRoute(error)) {
        yield* request(legacy.path, legacy.method);
        return;
      }
      throw _versionError(operation, error);
    }
  }

  static bool _isMissingRoute(AstrBotApiException error) =>
      error.problem == AstrBotApiProblem.unsupported &&
      {404, 405}.contains(error.httpStatus);

  AstrBotApiException _versionError(
    AstrBotOperation operation,
    AstrBotApiException error,
  ) {
    if (!_isMissingRoute(error)) return error;
    const introduced = {
      AstrBotOperation.exportLogs: (4, 29, 2),
      AstrBotOperation.listTraces: (4, 29, 2),
      AstrBotOperation.getTraceDetail: (4, 29, 2),
    };
    final minimum = introduced[operation];
    final version = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:$|[-+])')
        .firstMatch(_serverVersion?.call() ?? '');
    if (minimum == null || version == null) return error;
    final actual = [for (var i = 1; i <= 3; i++) int.parse(version[i]!)];
    final required = [minimum.$1, minimum.$2, minimum.$3];
    for (var i = 0; i < actual.length; i++) {
      if (actual[i] < required[i]) {
        return AstrBotApiException(
          AstrBotApiProblem.versionUnsupported,
          httpStatus: error.httpStatus,
        );
      }
      if (actual[i] > required[i]) break;
    }
    return error;
  }
}

const _legacyRequests = {
  AstrBotOperation.login: (
    method: DashboardMethod.post,
    path: '/api/auth/login',
  ),
  AstrBotOperation.logout: (
    method: DashboardMethod.post,
    path: '/api/auth/logout',
  ),
  AstrBotOperation.getAuthSetupStatus: (
    method: DashboardMethod.get,
    path: '/api/auth/setup-status',
  ),
  AstrBotOperation.setupAuth: (
    method: DashboardMethod.post,
    path: '/api/auth/setup',
  ),
  AstrBotOperation.setupTotp: (
    method: DashboardMethod.post,
    path: '/api/auth/totp/setup',
  ),
  AstrBotOperation.recoverTotp: (
    method: DashboardMethod.post,
    path: '/api/auth/totp/recovery',
  ),
  AstrBotOperation.updateAuthAccount: (
    method: DashboardMethod.post,
    path: '/api/auth/account/edit',
  ),
  AstrBotOperation.getVersion: (
    method: DashboardMethod.get,
    path: '/api/stat/version',
  ),
  AstrBotOperation.getPublicVersions: (
    method: DashboardMethod.get,
    path: '/api/stat/versions',
  ),
  AstrBotOperation.getStartTime: (
    method: DashboardMethod.get,
    path: '/api/stat/start-time',
  ),
  AstrBotOperation.getLogHistory: (
    method: DashboardMethod.get,
    path: '/api/log-history',
  ),
  AstrBotOperation.streamLiveLogs: (
    method: DashboardMethod.get,
    path: '/api/live-log',
  ),
  AstrBotOperation.testGhproxyConnection: (
    method: DashboardMethod.post,
    path: '/api/stat/test-ghproxy-connection',
  ),
  AstrBotOperation.restartCore: (
    method: DashboardMethod.post,
    path: '/api/stat/restart-core',
  ),
  AstrBotOperation.checkUpdate: (
    method: DashboardMethod.get,
    path: '/api/update/check',
  ),
  AstrBotOperation.listReleases: (
    method: DashboardMethod.get,
    path: '/api/update/releases',
  ),
  AstrBotOperation.updateCore: (
    method: DashboardMethod.post,
    path: '/api/update/do',
  ),
  AstrBotOperation.updateDashboard: (
    method: DashboardMethod.post,
    path: '/api/update/dashboard',
  ),
  AstrBotOperation.getUpdateProgress: (
    method: DashboardMethod.get,
    path: '/api/update/progress',
  ),
  AstrBotOperation.installPipPackage: (
    method: DashboardMethod.post,
    path: '/api/update/pip-install',
  ),
};

Object? _requestBody(Object? body, String? mediaType) {
  if (body case final ApiRequestBody payload) {
    if (payload.mediaType == Headers.jsonContentType)
      return jsonEncode(_wire(payload.value));
    body = payload.value;
  }
  if (mediaType == Headers.jsonContentType && body != null)
    return jsonEncode(_wire(body));
  if (mediaType != 'multipart/form-data') return _wire(body);
  if (body == null || body is FormData) return body;
  final data = _jsonObject(_wire(body));
  final form = FormData();
  void add(String key, Object? value) {
    if (value is MultipartFile) {
      form.files.add(MapEntry(key, value));
    } else if (value is Iterable<Object?>) {
      for (final item in value) {
        add(key, item);
      }
    } else if (value != null) {
      form.fields.add(
        MapEntry(key, value is Map ? jsonEncode(value) : value.toString()),
      );
    }
  }

  data.forEach(add);
  return form;
}

String? _requestMedia(ApiRequestBody? body, Set<String> allowed) {
  if (body == null) return null;
  if (!allowed.contains(body.mediaType))
    throw ArgumentError.value(body.mediaType, 'mediaType');
  return body.mediaType;
}

Object? _decodeDocumentJson(List<int> bytes, int status) {
  if (bytes.isEmpty) return null;
  return DashboardNetwork.decodeJson(
    jsonDecode(utf8.decode(bytes)),
    status,
    envelope: false,
  );
}

Object? _wire(Object? value) => switch (value) {
  ApiJsonModel() => value.toJson().map(
    (key, item) => MapEntry(key, _wire(item)),
  ),
  Uint8List() => value,
  Map<String, Object?>() => value.map(
    (key, item) => MapEntry(key, _wire(item)),
  ),
  Iterable<Object?>() => value.map(_wire).toList(),
  _ => value,
};

Map<String, dynamic> _additionalFields(
  Map<String, dynamic> extra,
  Set<String> known,
) => {
  for (final entry in extra.entries)
    if (!known.contains(entry.key)) entry.key: _wire(entry.value),
};

T _jsonValue<T>(Object? value) {
  if (value is T) return value;
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

Map<String, dynamic> _jsonObject(Object? value) =>
    _jsonValue<Map<String, dynamic>>(value);

List<T> _jsonList<T>(Object? value, T Function(Object?) decode) =>
    _jsonValue<List<Object?>>(value).map(decode).toList(growable: false);

Map<String, T> _jsonMap<T>(Object? value, T Function(Object?) decode) =>
    _jsonObject(value).map((key, item) => MapEntry(key, decode(item)));

Stream<DashboardSseEvent> _parseEvents(
  Stream<List<int>> bytes, {
  void Function(String)? onComment,
}) async* {
  final data = StringBuffer();
  String? id;
  String? event;
  Duration? retry;
  var hasData = false;
  await for (final line in _eventLines(bytes)) {
    if (line.isEmpty) {
      if (hasData)
        yield DashboardSseEvent(
          data: data.toString(),
          event: event ?? 'message',
          id: id,
          retry: retry,
        );
      data.clear();
      event = null;
      hasData = false;
      continue;
    }
    if (line.startsWith(':')) {
      onComment?.call(line.substring(1).trim());
      continue;
    }
    final separator = line.indexOf(':');
    final field = separator < 0 ? line : line.substring(0, separator);
    var value = separator < 0 ? '' : line.substring(separator + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'data':
        if (hasData) data.writeln();
        data.write(value);
        hasData = true;
        if (data.length > DashboardNetwork.maxResponseSize)
          throw const FormatException('SSE frame is too large');
      case 'event':
        event = value.isEmpty ? null : value;
      case 'id':
        if (!value.contains('\u0000')) id = value;
      case 'retry':
        final milliseconds = RegExp(r'^\d+$').hasMatch(value)
            ? int.tryParse(value)
            : null;
        if (milliseconds != null) retry = Duration(milliseconds: milliseconds);
    }
  }
}

Stream<String> _eventLines(Stream<List<int>> bytes) async* {
  final line = StringBuffer();
  var skipLf = false;
  await for (final chunk in utf8.decoder.bind(bytes)) {
    for (final unit in chunk.codeUnits) {
      if (unit == 10 && skipLf) {
        skipLf = false;
        continue;
      }
      skipLf = unit == 13;
      if (unit == 10 || skipLf) {
        yield line.toString();
        line.clear();
      } else {
        line.writeCharCode(unit);
        if (line.length > DashboardNetwork.maxResponseSize)
          throw const FormatException('SSE line is too large');
      }
    }
  }
}
