// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../models/connection_problem.dart';

/// The probe, native HTTP pool and WebSocket handshake share this policy.
HttpClient dashboardHttpClient(Uri origin, {String? certificateFingerprint}) {
  final client = HttpClient(
    context: certificateFingerprint == null
        ? null
        : SecurityContext(withTrustedRoots: false),
  );
  // No proxy or redirect may forward native credentials to another origin.
  client.findProxy = (uri) {
    if (uri.origin != origin.origin) {
      throw const ConnectionFailure(ConnectionProblem.invalidDashboard);
    }
    return 'DIRECT';
  };
  if (certificateFingerprint != null) {
    client.badCertificateCallback = (certificate, host, port) =>
        origin.host == host &&
        origin.port == port &&
        sha256.convert(certificate.der).toString() == certificateFingerprint;
  }
  return client;
}

/// Checks API availability independently of the user's Dashboard session.
class DashboardProbe {
  DashboardProbe(this.address, {this.fingerprint, this.viaSsh = false});

  final Uri address;
  final String? fingerprint;
  final bool viaSsh;
  HttpClient? _probe;

  ConnectionProblem get _unreachable => viaSsh
      ? ConnectionProblem.dashboardUnavailable
      : ConnectionProblem.directUnreachable;

  Future<void> check() async {
    const timeout = Duration(seconds: 8);
    final client = _probe = dashboardHttpClient(
      address,
      certificateFingerprint: fingerprint,
    )..connectionTimeout = timeout;
    try {
      await _check(client).timeout(timeout);
    } on HandshakeException {
      throw ConnectionFailure(
        fingerprint == null
            ? ConnectionProblem.certificateRejected
            : ConnectionProblem.certificateChanged,
      );
    } on TlsException {
      throw const ConnectionFailure(ConnectionProblem.certificateRejected);
    } on SocketException catch (error) {
      final code = error.osError?.errorCode;
      throw ConnectionFailure(
        !viaSsh && (code == 1 || code == 13)
            ? ConnectionProblem.networkPermission
            : _unreachable,
      );
    } on UnsupportedError {
      throw ConnectionFailure(
        viaSsh ? _unreachable : ConnectionProblem.cleartextBlocked,
      );
    } on StateError {
      throw ConnectionFailure(
        !viaSsh && address.scheme == 'http'
            ? ConnectionProblem.cleartextBlocked
            : _unreachable,
      );
    } on TimeoutException {
      throw ConnectionFailure(_unreachable);
    } on HttpException {
      throw ConnectionFailure(_unreachable);
    } on FormatException {
      throw const ConnectionFailure(ConnectionProblem.invalidDashboard);
    } finally {
      client.close(force: true);
      if (identical(_probe, client)) _probe = null;
    }
  }

  Future<void> _check(HttpClient client) async {
    for (final path in [
      '/api/v1/auth/setup-status',
      '/api/auth/setup-status',
    ]) {
      final request = await client.getUrl(address.resolve(path));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      if (response.statusCode >= 500) {
        throw const ConnectionFailure(
          ConnectionProblem.dashboardApiUnavailable,
        );
      }
      if (response.statusCode == 404 || response.statusCode == 405) {
        await _body(response);
        continue;
      }
      if (response.statusCode == 200 &&
          response.headers.contentType?.mimeType == 'application/json') {
        if (jsonDecode(await _body(response)) case {
          'status': 'ok',
          'data': {'setup_required': bool _},
        }) {
          return;
        }
      }
      break;
    }
    throw const ConnectionFailure(ConnectionProblem.invalidDashboard);
  }

  Future<String> _body(HttpClientResponse response) =>
      utf8.decoder.bind(_bounded(response)).join();

  Stream<List<int>> _bounded(HttpClientResponse response) async* {
    var size = 0;
    await for (final chunk in response) {
      size += chunk.length;
      if (size > 64 * 1024) throw const FormatException();
      yield chunk;
    }
  }

  void close() => _probe?.close(force: true);
}
