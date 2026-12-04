// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api/astrbot_api.dart';
import '../core/api/dashboard_network.dart';
import '../models/connection_profile.dart';
import 'connection_controller.dart';
import 'dashboard_auth.dart';

class DashboardSession extends ChangeNotifier {
  DashboardSession(this.connection, DashboardNetwork network, this.profile)
    : _auth = DashboardAuth(connection.store, network, profile.instanceId) {
    _api = AstrBotApi(network, _auth);
    _auth.addListener(_changed);
    connection.addListener(_changed);
    unawaited(_auth.restore());
  }

  final ConnectionController connection;
  final ConnectionProfile profile;
  final DashboardAuth _auth;
  late final AstrBotApi _api;
  AstrBotOverview? overview;
  AstrBotApiProblem? _overviewProblem;
  bool loadingOverview = false;
  bool _disposed = false;
  bool _wasAuthenticated = false;
  ConnectionChannel? _lastChannel;
  int _overviewGeneration = 0;

  ConnectionChannel? get _channel {
    final channel = connection.channel;
    return channel?.instanceId == profile.instanceId ? channel : null;
  }

  bool get online => !_disposed && _channel != null;
  bool get authenticated => _auth.authenticated;
  bool get restoring => _auth.restoring;
  bool get canRetryRestore =>
      !restoring &&
      _auth.problem != null &&
      (_auth.hasSavedSession ||
          _auth.problem == AstrBotApiProblem.credentialStorage);
  bool get pendingCredentialRemoval => _auth.deletionPending;
  String? get username => _auth.username;
  AstrBotApiProblem? get overviewProblem =>
      authenticated ? _overviewProblem : _auth.problem;

  AstrBotApi get api {
    if (!online) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    if (!authenticated) {
      throw const AstrBotApiException(AstrBotApiProblem.expired);
    }
    return _api;
  }

  void _changed() {
    final channel = _channel;
    final signedIn = authenticated;
    final changed = channel != _lastChannel || signedIn != _wasAuthenticated;
    _lastChannel = channel;
    _wasAuthenticated = signedIn;
    if (changed) {
      _overviewGeneration++;
      loadingOverview = false;
      if (!signedIn) {
        overview = null;
        _overviewProblem = null;
      }
    }
    notifyListeners();
    if (changed && channel != null && signedIn) unawaited(refreshOverview());
  }

  Future<void> signIn(String name, String password, {String? code}) =>
      _auth.signIn(name, password, code: code);

  Future<void> signOut() => _auth.signOut();

  Future<void> revalidate() => _auth.revalidate();

  Future<void> retryRestore() =>
      _auth.hasSavedSession ? _auth.revalidate() : _auth.retryStorage();

  Future<void> refreshOverview() async {
    if (loadingOverview || !online || !authenticated) return;
    final generation = _overviewGeneration;
    loadingOverview = true;
    _overviewProblem = null;
    notifyListeners();
    try {
      final data = await api.fetchOverview();
      if (_current(generation)) overview = data;
    } on AstrBotApiException catch (error) {
      if (_current(generation)) _overviewProblem = error.problem;
    } finally {
      if (_current(generation)) {
        loadingOverview = false;
        notifyListeners();
      }
    }
  }

  bool _current(int generation) =>
      !_disposed && generation == _overviewGeneration;

  @override
  void dispose() {
    _disposed = true;
    connection.removeListener(_changed);
    _auth.removeListener(_changed);
    _auth.dispose();
    super.dispose();
  }
}
