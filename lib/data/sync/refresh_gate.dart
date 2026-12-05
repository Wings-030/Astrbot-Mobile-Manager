// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

/// One in-flight read per resource. Scope/channel changes invalidate its lease.
class RefreshGate {
  int _generation = 0;
  Future<void>? _pending;
  DateTime? _success;

  bool get refreshing => _pending != null;

  void invalidate() {
    _generation++;
    _pending = null;
    _success = null;
  }

  Future<void> run({
    required DateTime now,
    required Duration maxAge,
    required bool force,
    required Future<bool> Function(bool Function() isCurrent) refresh,
    required void Function() onChanged,
  }) {
    if (_pending case final pending?) return pending;
    if (!force && _success != null && now.difference(_success!) < maxAge) {
      return Future.value();
    }

    final generation = _generation;
    bool isCurrent() => _generation == generation;
    final result = Future<void>.microtask(() async {
      try {
        if (isCurrent() && await refresh(isCurrent) && isCurrent()) {
          _success = now;
        }
      } finally {
        if (isCurrent()) {
          _pending = null;
          onChanged();
        }
      }
    });
    _pending = result;
    onChanged();
    return result;
  }
}
