// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:astrbot_mobile_manager/screens/webui/webui_isolation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'WebUI stays blocked through page retirement and website data removal',
    () async {
      final retired = Completer<void>();
      final clearing = Completer<void>();
      final cleared = Completer<void>();
      var pending = false;
      var clears = 0;
      late final WebUiIsolation isolation;
      isolation = WebUiIsolation(
        unmount: () async => isolation.retire(() => retired.future),
        clearWebsiteData: () {
          clears++;
          clearing.complete();
          return cleared.future;
        },
        readPending: () async => pending,
        writePending: (value) async => pending = value,
      );

      expect(await isolation.ensureClean(), isTrue);
      expect(clears, 0);
      final logout = isolation.invalidate();
      expect(isolation.blocked, isTrue);
      final reopen = isolation.ensureClean();
      final nextAccount = isolation.invalidate();
      await Future<void>.delayed(Duration.zero);
      expect(pending, isTrue);
      expect(clears, 0);
      retired.complete();
      await clearing.future;
      expect(isolation.blocked, isTrue);
      cleared.complete();
      expect(
        await Future.wait([logout, reopen, nextAccount]),
        everyElement(isTrue),
      );
      expect(isolation.blocked, isFalse);
      expect(pending, isFalse);
      expect(clears, 1);
    },
  );

  test(
    'Failed website cleanup remains pending and is retried after restart',
    () async {
      var pending = false;
      var shouldFail = true;
      var clears = 0;
      WebUiIsolation newIsolation() => WebUiIsolation(
        unmount: () async {},
        clearWebsiteData: () async {
          clears++;
          if (shouldFail) throw StateError('Platform store unavailable');
        },
        readPending: () async => pending,
        writePending: (value) async => pending = value,
      );

      final previous = newIsolation();
      expect(await previous.invalidate(), isFalse);
      expect(previous.blocked, isTrue);
      expect(pending, isTrue);

      shouldFail = false;
      final restarted = newIsolation();
      expect(await restarted.ensureClean(), isTrue);
      expect(restarted.blocked, isFalse);
      expect(pending, isFalse);
      expect(clears, 2);
    },
  );
}
