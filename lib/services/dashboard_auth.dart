// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api/astrbot_sdk.dart';
import '../core/api/dashboard_network.dart';
import '../core/storage/connection_store.dart';
import 'connection_controller.dart';

/// Owns the native bearer session for the selected instance.
class DashboardAuth extends ChangeNotifier {
  DashboardAuth(this.store, this.network, this.instanceId) {
    network.connection.addListener(_connectionChanged);
  }

  final ConnectionStore store;
  final DashboardNetwork network;
  final String instanceId;

  DashboardCredential? _credential;
  ConnectionChannel? _lastChecked;
  ConnectionChannel? _verifiedChannel;
  bool _trustedLocalCredential = false;
  ConnectionChannel? _checking;
  Future<void>? _validation;
  Timer? _retryValidation;
  int _validationFailures = 0;
  bool _reading = false;
  bool _validated = false;
  bool _signingIn = false;
  bool _deletionPending = false;
  bool _disposed = false;
  int _operation = 0;
  AstrBotApiProblem? problem;
  String? _serverVersion;

  String? get serverVersion => _serverVersion;

  AstrBotSdk get sdk => AstrBotSdk(
    network,
    instanceId,
    authorization: () => authorization,
    serverVersion: () => _serverVersion,
  );

  AstrBotSdk _onChannel(
    ConnectionChannel channel, {
    DashboardCredential? credential,
  }) => AstrBotSdk(
    network,
    instanceId,
    channel: channel,
    authorization: () =>
        credential == null ? authorization : _authorizationFor(credential),
  );

  Future<GetVersionData> readVersion() async {
    final operation = _operation;
    final data = await sdk.getVersion();
    if (data['version'] case final String version when _current(operation)) {
      _serverVersion = version;
    }
    return data;
  }

  bool get authenticated => _validated && !_disposed;
  bool get restoring => _reading || (!authenticated && _checking != null);
  bool get verifiedOnChannel =>
      authenticated && _verifiedChannel != null && _verifiedChannel == _channel;

  ({String username, String hostPin})? get cacheIdentity {
    final credential = _credential;
    if ((!authenticated && !_trustedLocalCredential) || credential == null) {
      return null;
    }
    return (username: credential.username, hostPin: credential.hostPin);
  }

  bool get hasSavedSession => _credential != null;
  bool get deletionPending => _deletionPending;
  String? get username => authenticated ? _credential?.username : null;

  DashboardAuthorization get authorization {
    final credential = _credential;
    if (!authenticated || credential == null) {
      throw const AstrBotApiException(AstrBotApiProblem.expired);
    }
    return _authorizationFor(credential);
  }

  DashboardAuthorization _authorizationFor(DashboardCredential credential) => (
    token: credential.token,
    isCurrent: () =>
        !_disposed &&
        identical(_credential, credential) &&
        (_channel == null ||
            network.connection.verifiedHostPin == credential.hostPin),
    expire: () {
      // Clear synchronously so simultaneous 401s enqueue a single deletion.
      if (_disposed || !identical(_credential, credential)) return;
      unawaited(_discard(AstrBotApiProblem.expired));
    },
  );

  Future<void> restore({String? sshEndpoint, String? directTrust}) async {
    if (_disposed ||
        _reading ||
        _signingIn ||
        _deletionPending ||
        _credential != null) {
      return;
    }
    final operation = _operation;
    _reading = true;
    problem = null;
    notifyListeners();
    try {
      final saved = await store.readDashboardCredential(instanceId);
      if (!_current(operation)) return;
      _credential = saved;
      if (saved != null) {
        final pin = sshEndpoint == null
            ? directTrust
            : await store.readPin(sshEndpoint);
        if (_current(operation) && identical(_credential, saved)) {
          _trustedLocalCredential = pin == saved.hostPin;
        }
      }
    } catch (_) {
      if (_current(operation)) problem = AstrBotApiProblem.credentialStorage;
    } finally {
      if (_current(operation)) {
        _reading = false;
        _connectionChanged();
        notifyListeners();
      }
    }
  }

  ConnectionChannel? get _channel {
    final channel = network.connection.channel;
    return channel?.instanceId == instanceId ? channel : null;
  }

  void _connectionChanged() {
    final channel = _channel;
    if (channel != _checking) {
      _checking = null;
      _validation = null;
    }
    if (channel == null || !network.connection.foreground) {
      _retryValidation?.cancel();
      _retryValidation = null;
    }
    if (channel != null &&
        network.connection.foreground &&
        channel != _lastChecked) {
      unawaited(revalidate());
    }
  }

  Future<void> revalidate() {
    final channel = _channel;
    final credential = _credential;
    if (_disposed ||
        _signingIn ||
        channel == null ||
        !network.connection.foreground ||
        credential == null) {
      return Future.value();
    }
    if (_checking == channel && _validation != null) return _validation!;
    _retryValidation?.cancel();
    _retryValidation = null;
    if (_lastChecked != channel) _validationFailures = 0;
    _checking = _lastChecked = channel;
    final operation = _operation;
    return _validation = Future<void>.microtask(
      () => _validate(channel, credential, operation),
    );
  }

  Future<void> _validate(
    ConnectionChannel channel,
    DashboardCredential credential,
    int operation,
  ) async {
    if (!_current(operation) || channel != _channel || _checking != channel) {
      return;
    }
    if (!network.connection.foreground || _signingIn) {
      _checking = null;
      _validation = null;
      return;
    }
    final hostPin = network.connection.verifiedHostPin;
    if (hostPin != credential.hostPin) {
      await _discard(null);
      return;
    }
    problem = null;
    notifyListeners();
    try {
      // This v1 endpoint requires system scope, including for Dashboard JWTs.
      final data = await _onChannel(
        channel,
        credential: credential,
      ).getVersion();
      if (_current(operation) && _checking == channel) {
        if (data['version'] case final String version) {
          _serverVersion = version;
        } else {
          throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
        }
        _verifiedChannel = channel;
        _validated = true;
        _validationFailures = 0;
      }
    } on AstrBotApiException catch (error) {
      if (_current(operation) && _checking == channel) {
        _verifiedChannel = null;
        problem = error.problem;
        if (error.problem == AstrBotApiProblem.unavailable &&
            network.connection.foreground) {
          final delay = Duration(seconds: 2 << _validationFailures);
          if (_validationFailures < 4) _validationFailures++;
          _retryValidation = Timer(delay, () => unawaited(revalidate()));
        }
      }
    } finally {
      if (_current(operation) && _checking == channel) {
        _checking = null;
        _validation = null;
        notifyListeners();
      }
    }
  }

  Future<void> signIn(
    String name,
    String password, {
    String? code,
    String? setupConfirmation,
  }) async {
    if (_disposed ||
        restoring ||
        _signingIn ||
        authenticated ||
        _deletionPending) {
      return;
    }
    final channel = network.requireChannel(instanceId);
    final hostPin = network.connection.verifiedHostPin;
    if (hostPin == null) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final operation = ++_operation;
    _signingIn = true;
    try {
      final sdk = _onChannel(channel);
      final setup = await sdk.getAuthSetupStatus();
      if (!_current(operation)) return;
      if (setup is! Map<String, dynamic>) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      if (setupConfirmation == null &&
          (setup['setup_required'] == true ||
              setup['password_upgrade_required'] == true)) {
        throw const AstrBotApiException(AstrBotApiProblem.setupRequired);
      }
      if (setupConfirmation != null &&
          (setup['setup_required'] != true ||
              setup['skip_default_password_auth'] != true)) {
        throw const AstrBotApiException(AstrBotApiProblem.setupRequired);
      }
      final data = setupConfirmation == null
          ? await sdk.login(
              body: LoginRequest(
                username: name,
                password: password,
                code: code,
              ),
            )
          : await sdk.setupAuth(
              body: SetupAuthRequest(
                username: name,
                password: password,
                confirmPassword: setupConfirmation,
              ),
              options: const ApiCallOptions(retryOnReconnect: false),
            );
      if (!_current(operation)) return;
      if (data is! Map<String, dynamic>) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      if (data['password_upgrade_required'] == true) {
        throw const AstrBotApiException(AstrBotApiProblem.setupRequired);
      }
      final token = data['token'];
      if (token is! String || !DashboardCredential.validToken(token)) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      final account = data['username'];
      final credential = DashboardCredential(
        username: account is String && account.trim().isNotEmpty
            ? account
            : name,
        token: token,
        hostPin: hostPin,
      );
      try {
        await store.saveDashboardCredential(instanceId, credential);
      } catch (_) {
        throw const AstrBotApiException(AstrBotApiProblem.credentialStorage);
      }
      if (!_current(operation)) return;
      _credential = credential;
      _lastChecked = _verifiedChannel = channel;
      _validated = true;
      _deletionPending = false;
      problem = null;
    } finally {
      if (_current(operation)) {
        _signingIn = false;
        if (authenticated) _connectionChanged();
        notifyListeners();
      }
    }
  }

  Future<void> signOut() {
    if (_disposed) return Future.value();
    return _delete(_clear(null));
  }

  Future<void> notifyLogout() async {
    final channel = _channel;
    if (channel == null || !verifiedOnChannel) return;
    await _onChannel(channel)
        .logout(options: const ApiCallOptions(retryOnReconnect: false));
  }

  Future<void> upgradePassword(
    String name,
    String password,
    String next, {
    String? code,
  }) async {
    if (_disposed ||
        authenticated ||
        restoring ||
        _signingIn ||
        _deletionPending)
      return;
    final channel = network.requireChannel(instanceId);
    final pin = network.connection.verifiedHostPin;
    if (pin == null)
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    final operation = ++_operation;
    bool current() =>
        _current(operation) &&
        _channel == channel &&
        network.connection.verifiedHostPin == pin;

    _signingIn = true;
    try {
      final sdk = _onChannel(channel);
      final setup = await sdk.getAuthSetupStatus();
      if (!current())
        throw const AstrBotApiException(AstrBotApiProblem.unavailable);
      if (setup is! Map<String, dynamic>) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      if (setup['setup_required'] != true &&
          setup['password_upgrade_required'] != true) {
        throw const AstrBotApiException(AstrBotApiProblem.rejected);
      }
      const write = ApiCallOptions(retryOnReconnect: false);
      final login = await sdk.login(
        body: LoginRequest(username: name, password: password, code: code),
        options: write,
      );
      if (!current())
        throw const AstrBotApiException(AstrBotApiProblem.unavailable);
      final token = login is Map<String, dynamic> ? login['token'] : null;
      if (token is! String || !DashboardCredential.validToken(token)) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      var authorized = true;
      final upgrade = AstrBotSdk(
        network,
        instanceId,
        channel: channel,
        authorization: () => (
          token: token,
          isCurrent: () => authorized && current(),
          expire: () => authorized = false,
        ),
      );
      if (setup['setup_required'] == true) {
        await upgrade.setupAuth(
          body: SetupAuthRequest(
            username: name,
            password: next,
            confirmPassword: next,
          ),
          options: const ApiCallOptions(
            retryOnReconnect: false,
            authenticateSetup: true,
          ),
        );
      } else {
        await upgrade.updateAuthAccount(
          body: UpdateAccountRequest(
            password: password,
            newPassword: next,
            confirmPassword: next,
          ),
          options: write,
        );
      }
      authorized = false;
    } finally {
      if (_current(operation)) {
        _signingIn = false;
        notifyListeners();
      }
    }
  }

  Future<void> retryStorage({String? sshEndpoint, String? directTrust}) async {
    if (_deletionPending) {
      await _discard(null);
    } else {
      await restore(sshEndpoint: sshEndpoint, directTrust: directTrust);
    }
  }

  Future<void> _discard(AstrBotApiProblem? reason) async {
    try {
      await _delete(_clear(reason));
    } on AstrBotApiException {
      // _delete reports the storage failure to the session.
    }
  }

  int _clear(AstrBotApiProblem? reason) {
    final operation = ++_operation;
    _credential = null;
    _serverVersion = null;
    _validated = _reading = _signingIn = false;
    _deletionPending = true;
    _trustedLocalCredential = false;
    _checking = _lastChecked = _verifiedChannel = null;
    _validation = null;
    _retryValidation?.cancel();
    _retryValidation = null;
    problem = reason;
    network.invalidateRequests(instanceId);
    notifyListeners();
    return operation;
  }

  Future<void> _delete(int operation) async {
    try {
      await store.deleteDashboardCredential(instanceId);
      if (_current(operation)) {
        _deletionPending = false;
        notifyListeners();
      }
    } catch (_) {
      if (_current(operation)) {
        problem = AstrBotApiProblem.credentialStorage;
        notifyListeners();
      }
      throw const AstrBotApiException(AstrBotApiProblem.credentialStorage);
    }
  }

  bool _current(int operation) => !_disposed && _operation == operation;

  @override
  void dispose() {
    _disposed = true;
    _retryValidation?.cancel();
    network.connection.removeListener(_connectionChanged);
    super.dispose();
  }
}
