// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/api/direct_connection.dart';
import '../core/ssh/ssh_connector.dart';
import '../core/storage/connection_store.dart';
import '../core/tunnel/local_tunnel.dart';
import '../models/connection_problem.dart';
import '../models/connection_profile.dart';

enum ConnectionPhase { idle, connecting, connected, retrying, error }

typedef ConnectionChannel = ({
  String instanceId,
  Uri address,
  int generation,
  String? certificateFingerprint,
});

class ConnectionController extends ChangeNotifier {
  ConnectionController(this.store, this.connector);

  final ConnectionStore store;
  final SshConnector connector;
  ConnectionProfile? profile;
  ConnectionPhase phase = ConnectionPhase.idle;
  ConnectionProblem? problem;
  HostKeyChallenge? hostKey;
  Uri? uri;

  bool get connectionRequested => _requested;
  bool get foreground => _foreground;
  int get connectionIntent => _intent;
  bool get trustBlocked =>
      hostKey != null ||
      problem == ConnectionProblem.certificateChanged ||
      problem == ConnectionProblem.certificateRejected;
  String? get verifiedHostPin => phase == ConnectionPhase.connected
      ? _session?.hostPin ?? profile?.directTrust
      : null;
  ConnectionChannel? get channel => switch ((phase, profile, uri)) {
    (ConnectionPhase.connected, final profile?, final address?) => (
      instanceId: profile.instanceId,
      address: address,
      generation: _generation,
      certificateFingerprint: profile.certificateFingerprint,
    ),
    _ => null,
  };

  bool _foreground = true;
  bool _requested = false;
  bool _disposed = false;
  int _intent = 0;
  int _generation = 0;
  int _retries = 0;
  Future<void>? _checking;
  Future<void>? _attempt;
  Future<void>? _closing;
  Timer? _retry;
  Timer? _heartbeat;
  Completer<bool>? _trust;
  LocalTunnel? _tunnel;
  SshSession? _session;
  DirectConnection? _direct;
  VoidCallback? _cancelSshAttempt;

  Future<void> start(
    ConnectionProfile newProfile, {
    bool connect = true,
  }) async {
    if (_disposed) return;
    _intent++;
    profile = newProfile;
    _requested = connect;
    final closing = _resetChannel();
    final generation = _generation;
    await closing;
    if (connect && _current(generation)) await _connect();
  }

  Future<void> retry() async {
    final intent = _intent;
    await _closing;
    if (_disposed || intent != _intent) return;
    _retry?.cancel();
    _retries = 0;
    _requested = true;
    await _connect();
  }

  Future<void> _connect() {
    if (_closing != null || _disposed) return Future<void>.value();
    return _attempt ??= Future<void>.microtask(_establish).whenComplete(() {
      _attempt = null;
    });
  }

  Future<void> _establish() async {
    final selected = profile;
    if (_closing != null ||
        !_foreground ||
        !_requested ||
        selected == null ||
        phase == ConnectionPhase.connecting ||
        phase == ConnectionPhase.connected) {
      return;
    }
    final generation = ++_generation;
    phase = ConnectionPhase.connecting;
    problem = null;
    hostKey = null;
    _notify();

    SshSession? opened;
    LocalTunnel? created;
    try {
      if (!selected.usesSsh) {
        final direct = _direct = DirectConnection(selected);
        await direct.check();
        if (_current(generation)) _connected(direct.address);
        return;
      }
      final credentials = await _loadCredentials(selected);
      if (!_current(generation)) return;
      final session = opened = await connector.connect(
        selected,
        credentials,
        (challenge) => _askTrust(generation, challenge),
        onAbortAvailable: (abort) {
          if (_current(generation)) {
            _cancelSshAttempt = abort;
          } else {
            abort();
          }
        },
      );
      if (!_current(generation)) return;
      _cancelSshAttempt = null;
      _session = session;
      unawaited(
        session.done.then<void>(
          (_) => _lost(session),
          onError: (Object _, StackTrace _) => _lost(session),
        ),
      );

      final tunnel =
          _tunnel ??
          (created = await LocalTunnel.bind(
            preferredPort: await store.preferredPort(selected),
          ));
      if (!_current(generation)) return;
      if (created != null) {
        _tunnel = tunnel;
        unawaited(
          tunnel.done.then<void>((_) {
            if (identical(_tunnel, tunnel)) _listenerLost(tunnel);
          }),
        );
      }
      await tunnel.attach(session, selected);
      if (!_current(generation)) return;
      try {
        await store.savePort(selected, tunnel.uri.port);
      } catch (_) {
        // An active tunnel still works if the next launch cannot reuse its origin.
      }
      if (!_current(generation)) return;
      _connected(tunnel.uri);
    } on ConnectionFailure catch (error) {
      if (_current(generation)) _failed(error.problem);
    } on FormatException {
      if (_current(generation)) _failed(ConnectionProblem.invalidDashboard);
    } catch (_) {
      if (_current(generation)) _failed(ConnectionProblem.storage);
    } finally {
      if (opened != null && !identical(_session, opened)) opened.close();
      if (created != null && !identical(_tunnel, created)) {
        await created.close();
      }
    }
  }

  void _connected(Uri address) {
    _retries = 0;
    uri = address;
    phase = ConnectionPhase.connected;
    _startHeartbeat();
    _notify();
  }

  Future<SshCredentials> _loadCredentials(ConnectionProfile selected) async {
    try {
      final credentials = await store.readCredentials(selected.instanceId);
      if (credentials != null) return credentials;
    } catch (_) {
      throw const ConnectionFailure(ConnectionProblem.storage);
    }
    throw const ConnectionFailure(ConnectionProblem.authentication);
  }

  bool _current(int generation) => !_disposed && _generation == generation;

  Future<bool> _askTrust(int generation, HostKeyChallenge challenge) async {
    if (!_current(generation)) return false;
    hostKey = challenge;
    if (challenge.expected != null) {
      _notify();
      return false;
    }
    final pending = _trust = Completer<bool>();
    _notify();
    return pending.future;
  }

  void answerHostTrust(bool accepted) {
    final pending = _trust;
    _trust = null;
    if (pending != null) {
      hostKey = null;
      pending.complete(accepted);
      _notify();
    }
  }

  Future<void> setForeground(bool foreground) async {
    if (_foreground == foreground) return;
    _foreground = foreground;
    _notify();
    if (!foreground) {
      _retry?.cancel();
      _heartbeat?.cancel();
      _heartbeat = null;
      return;
    }
    await _closing;
    if (_disposed || !_foreground) return;
    if (_requested &&
        (phase == ConnectionPhase.retrying || phase == ConnectionPhase.idle)) {
      await _connect();
    } else if (phase == ConnectionPhase.connected) {
      await _check();
      _startHeartbeat();
    }
  }

  void _startHeartbeat() {
    if (!_foreground || phase != ConnectionPhase.connected) return;
    _heartbeat ??= Timer.periodic(
      const Duration(seconds: 12),
      (_) => unawaited(_check()),
    );
  }

  Future<void> _check() {
    if (!_foreground || phase != ConnectionPhase.connected) {
      return Future.value();
    }
    return _checking ??= _ping(_generation);
  }

  Future<void> _ping(int generation) async {
    try {
      if (_direct case final direct?) {
        await direct.check();
      } else {
        await _session?.ping().timeout(const Duration(seconds: 5));
      }
    } on ConnectionFailure catch (error) {
      if (_current(generation)) _failed(error.problem);
    } catch (_) {
      if (_current(generation)) _failed(ConnectionProblem.lost);
    } finally {
      if (_current(generation)) _checking = null;
    }
  }

  void _lost(SshSession session) {
    if (!identical(_session, session)) return;
    _failed(ConnectionProblem.lost);
  }

  void _listenerLost(LocalTunnel tunnel) {
    _tunnel = null;
    uri = null;
    unawaited(tunnel.close());
    _failed(ConnectionProblem.localListener);
  }

  void _failed(ConnectionProblem failure) {
    _stopAttempt();
    if (profile?.usesSsh == false) uri = null;
    problem = failure;
    final transient = switch (failure) {
      ConnectionProblem.unreachable ||
      ConnectionProblem.directUnreachable ||
      ConnectionProblem.lost ||
      ConnectionProblem.localListener ||
      ConnectionProblem.dashboardUnavailable => true,
      _ => false,
    };
    if (_requested && transient) {
      phase = ConnectionPhase.retrying;
      if (_foreground) {
        final seconds = min(30, 2 << min(_retries++, 4));
        final delay = Duration(
          milliseconds: seconds * 1000 + Random().nextInt(500),
        );
        _retry = Timer(delay, () => unawaited(_connect()));
      }
    } else {
      phase = ConnectionPhase.error;
    }
    if (failure != ConnectionProblem.hostKeyChanged) hostKey = null;
    _notify();
  }

  void _stopAttempt() {
    _generation++;
    _retry?.cancel();
    _heartbeat?.cancel();
    _heartbeat = null;
    _checking = null;
    final pendingTrust = _trust;
    _trust = null;
    pendingTrust?.complete(false);
    final cancel = _cancelSshAttempt;
    _cancelSshAttempt = null;
    cancel?.call();
    _direct?.close();
    _direct = null;
    _tunnel?.detach();
    final session = _session;
    _session = null;
    session?.close();
  }

  Future<void> disconnect({bool clearSelection = false}) {
    _intent++;
    _requested = false;
    if (clearSelection) profile = null;
    return _resetChannel();
  }

  Future<void> _resetChannel() {
    _retries = 0;
    final attempt = _attempt;
    final previous = _closing;
    _stopAttempt();
    final tunnel = _tunnel;
    _tunnel = null;
    // Never announce the old origin as usable after releasing its listener.
    phase = ConnectionPhase.idle;
    uri = null;
    hostKey = null;
    problem = null;
    final closing = Future.wait<void>([
      if (previous != null) previous,
      if (attempt != null) attempt,
      if (tunnel != null) tunnel.close(),
    ]).then<void>((_) {});
    _closing = closing;
    _notify();
    return closing.whenComplete(() {
      if (identical(_closing, closing)) _closing = null;
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(disconnect());
    super.dispose();
  }
}
