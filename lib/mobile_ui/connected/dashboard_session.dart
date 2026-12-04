// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_api.dart';
import '../../models/connection_profile.dart';
import '../../services/connection_controller.dart';

class DashboardSession extends ChangeNotifier {
  DashboardSession(this.connection, this.profile, this.origin) {
    _wasOnline = online;
    connection.addListener(_connectionChanged);
  }

  final ConnectionController connection;
  final ConnectionProfile profile;
  final Uri origin;
  late final _api = AstrBotApi(origin, onSessionExpired: _expired);
  AstrBotOverview? overview;
  AstrBotApiProblem? overviewProblem;
  String? username;
  bool loadingOverview = false;
  bool _disposed = false;
  int _generation = 0;
  late bool _wasOnline;

  bool get _sameServer =>
      connection.profile?.dashboardIdentity == profile.dashboardIdentity;

  bool get online =>
      _sameServer &&
      connection.uri == origin &&
      connection.phase == ConnectionPhase.connected;

  bool get authenticated => _api.signedIn;

  AstrBotApi get api {
    if (!online) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    if (!authenticated) {
      throw const AstrBotApiException(AstrBotApiProblem.expired);
    }
    return _api;
  }

  void _connectionChanged() {
    final reconnected = online && !_wasOnline;
    _wasOnline = online;
    if (!_sameServer || connection.uri != origin) {
      signOut();
    } else {
      notifyListeners();
    }
    if (reconnected && authenticated) unawaited(refreshOverview());
  }

  Future<void> signIn(String name, String password, {String? code}) async {
    if (!online) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final generation = ++_generation;
    await _api.signIn(username: name, password: password, code: code);
    if (_disposed ||
        generation != _generation ||
        !_sameServer ||
        connection.uri != origin) {
      _api.clearSession();
      return;
    }
    username = name;
    overviewProblem = null;
    notifyListeners();
    unawaited(refreshOverview());
  }

  void signOut() {
    _generation++;
    _api.clearSession();
    overview = null;
    overviewProblem = null;
    username = null;
    loadingOverview = false;
    if (!_disposed) notifyListeners();
  }

  void _expired() {
    _generation++;
    overview = null;
    username = null;
    overviewProblem = AstrBotApiProblem.expired;
    loadingOverview = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> refreshOverview() async {
    if (loadingOverview || !online || !authenticated) return;
    loadingOverview = true;
    overviewProblem = null;
    notifyListeners();
    final generation = _generation;
    try {
      final data = await api.fetchOverview();
      if (!_disposed && generation == _generation && authenticated && online) {
        overview = data;
      }
    } on AstrBotApiException catch (error) {
      if (!_disposed && generation == _generation && authenticated && online) {
        overviewProblem = error.problem;
      }
    } finally {
      if (!_disposed && generation == _generation) {
        loadingOverview = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    connection.removeListener(_connectionChanged);
    _api.close();
    super.dispose();
  }
}

String? dashboardLabel(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

Map<String, dynamic> dashboardObject(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

List<Map<String, dynamic>> dashboardRecords(Object? value) {
  if (value is List &&
      value.every((record) => record is Map<String, dynamic>)) {
    return value.cast<Map<String, dynamic>>();
  }
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

String dashboardSegment(String value) => Uri.encodeComponent(value);
