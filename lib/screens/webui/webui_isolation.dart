// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

class WebUiIsolation {
  WebUiIsolation({
    required this._unmount,
    required this._clearWebsiteData,
    required this._readPending,
    required this._writePending,
  });

  final Future<void> Function() _unmount;
  final Future<void> Function() _clearWebsiteData;
  final Future<bool> Function() _readPending;
  final Future<void> Function(bool) _writePending;
  final _retiring = <Future<void> Function()>{};
  Future<bool>? _cleanup;
  bool _dirty = false;

  bool get blocked => _dirty;

  void retire(Future<void> Function() stop) {
    _retiring.add(stop);
    unawaited(_finishRetiring(stop).then<void>((_) {}, onError: (Object _) {}));
  }

  Future<void> _finishRetiring(Future<void> Function() stop) async {
    await stop();
    _retiring.remove(stop);
  }

  Future<bool> invalidate() async {
    _dirty = true;
    final clean = await ensureClean();
    return clean && _dirty ? ensureClean() : clean;
  }

  Future<bool> ensureClean() {
    if (_cleanup case final pending?) return pending;
    return _cleanup = Future<bool>.microtask(() async {
      try {
        // A previous launch may have ended while the platform was cleaning up.
        final pending =
            _dirty ||
            await Future<bool>.sync(_readPending)
                .onError((Object _, StackTrace _) => true);
        if (!pending && !_dirty) return true;
        _dirty = true;
        await Future.wait([_unmount(), _writePending(true)]);
        await Future.wait(_retiring.toList().map(_finishRetiring));
        await _clearWebsiteData();
        await _writePending(false);
        _dirty = false;
        return true;
      } catch (_) {
        // An incomplete cleanup must keep both WebUI entry points blocked.
        _dirty = true;
        return false;
      }
    }).whenComplete(() => _cleanup = null);
  }
}
