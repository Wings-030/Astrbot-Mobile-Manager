// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/api/dashboard_probe.dart';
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
  int _foregroundRevision = 0;
  int _retries = 0;
  Future<void>? _checking;
  Future<void>? _attempt;
  Future<void>? _closing;
  Timer? _retry;
  Timer? _heartbeat;
  Completer<bool>? _trust;
  LocalTunnel? _tunnel;
  SshSession? _session;
  DashboardProbe? _dashboardProbe;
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
    if (_closing != null || _disposed || !_foreground) {
      return Future<void>.value();
    }
    if (_attempt case final pending?) return pending;
    if (phase == ConnectionPhase.retrying && _dashboardProbe != null) {
      return _check();
    }
    final generation = _generation;
    late final Future<void> attempt;
    attempt =
        Future<void>.microtask(() async {
          if (_current(generation)) await _establish();
        }).whenComplete(() {
          if (identical(_attempt, attempt)) _attempt = null;
        });
    return _attempt = attempt;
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
    _retry?.cancel();
    phase = ConnectionPhase.connecting;
    problem = null;
    hostKey = null;
    _notify();

    try {
      if (!_current(generation)) return;
      if (!selected.usesSsh) {
        final address = parseDashboardAddress(
          selected.method,
          selected.address.toString(),
        );
        await _verifyDashboard(
          DashboardProbe(address, fingerprint: selected.certificateFingerprint),
          generation,
        );
        return;
      }
      final credentials = await _loadCredentials(selected);
      if (!_current(generation)) return;
      final session = await connector.connect(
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
      if (!_current(generation)) {
        session.close();
        return;
      }
      _cancelSshAttempt = null;
      _session = session;
      unawaited(
        session.done.then<void>(
          (_) => _lost(session),
          onError: (Object _, StackTrace _) => _lost(session),
        ),
      );

      var tunnel = _tunnel;
      if (tunnel == null) {
        final preferredPort = await store.preferredPort(selected);
        if (!_current(generation)) return;
        final bound = await LocalTunnel.bind(preferredPort: preferredPort);
        if (!_current(generation)) {
          await bound.close();
          return;
        }
        tunnel = bound;
        _tunnel = bound;
        unawaited(
          bound.done.then<void>((_) {
            if (identical(_tunnel, bound)) _listenerLost(bound);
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
      await _verifyDashboard(
        DashboardProbe(tunnel.uri, viaSsh: true),
        generation,
      );
    } on ConnectionFailure catch (error) {
      if (_current(generation)) _probeFailed(error.problem);
    } on FormatException {
      if (_current(generation)) _failed(ConnectionProblem.invalidDashboard);
    } catch (_) {
      if (_current(generation)) _failed(ConnectionProblem.storage);
    }
  }

  Future<void> _verifyDashboard(DashboardProbe probe, int generation) async {
    _dashboardProbe = probe;
    await probe.check();
    if (_current(generation)) _connected(probe.address);
  }

  void _connected(Uri address) {
    _retry?.cancel();
    _retries = 0;
    uri = address;
    problem = null;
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
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    final revision = ++_foregroundRevision;
    if (!foreground) {
      _retry?.cancel();
      if (phase != ConnectionPhase.connected && _attempt != null) {
        _stopAttempt();
        if (phase == ConnectionPhase.connecting) {
          phase = ConnectionPhase.retrying;
          hostKey = null;
        }
      } else {
        _stopHeartbeat();
      }
      _notify();
      return;
    }
    _notify();
    await _closing;
    if (_disposed || revision != _foregroundRevision || !_requested) return;
    if (phase == ConnectionPhase.connected) {
      await _check();
      if (_disposed || revision != _foregroundRevision || !_requested) return;
      _startHeartbeat();
    }
    if (phase == ConnectionPhase.retrying || phase == ConnectionPhase.idle) {
      await _connect();
    }
  }

  void _startHeartbeat() {
    if (!_foreground || phase != ConnectionPhase.connected) return;
    _heartbeat ??= Timer.periodic(
      const Duration(seconds: 12),
      (_) => unawaited(_check()),
    );
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _checking = null;
    _dashboardProbe?.close();
  }

  Future<void> _check() {
    final probe = _dashboardProbe;
    if (!_foreground || probe == null) {
      return Future.value();
    }
    if (_checking case final pending?) return pending;
    late final Future<void> checking;
    checking = _probeChannel(probe, _generation, _foregroundRevision)
        .whenComplete(() {
          if (identical(_checking, checking)) _checking = null;
        });
    return _checking = checking;
  }

  Future<void> _probeChannel(
    DashboardProbe probe,
    int generation,
    int revision,
  ) async {
    bool current() => _current(generation) && revision == _foregroundRevision;

    try {
      await probe.check();
      if (current() && phase == ConnectionPhase.retrying) {
        _connected(probe.address);
      }
    } on ConnectionFailure catch (error) {
      if (current()) _probeFailed(error.problem);
    } catch (_) {
      if (current()) _failed(ConnectionProblem.lost);
    }
  }

  void _probeFailed(ConnectionProblem failure) {
    final retryApi =
        failure == ConnectionProblem.dashboardApiUnavailable ||
        (failure == ConnectionProblem.invalidDashboard &&
            phase != ConnectionPhase.connecting);
    if (!retryApi) {
      _failed(failure);
      return;
    }
    if (phase == ConnectionPhase.connected) _generation++;
    _stopHeartbeat();
    problem = failure;
    phase = ConnectionPhase.retrying;
    _scheduleRetry();
    _notify();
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
      _scheduleRetry();
    } else {
      phase = ConnectionPhase.error;
    }
    if (failure != ConnectionProblem.hostKeyChanged) hostKey = null;
    _notify();
  }

  void _scheduleRetry() {
    _retry?.cancel();
    if (!_requested || !_foreground) return;
    final seconds = min(30, 2 << min(_retries++, 4));
    final delay = Duration(
      milliseconds: seconds * 1000 + Random().nextInt(500),
    );
    _retry = Timer(delay, () => unawaited(_connect()));
  }

  void _stopAttempt() {
    _generation++;
    // A cancelled attempt can finish later while the replacement connects.
    _attempt = null;
    _retry?.cancel();
    _stopHeartbeat();
    final pendingTrust = _trust;
    _trust = null;
    pendingTrust?.complete(false);
    final cancel = _cancelSshAttempt;
    _cancelSshAttempt = null;
    cancel?.call();
    _dashboardProbe = null;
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
