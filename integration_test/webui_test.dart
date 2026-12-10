// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:astrbot_mobile_manager/screens/webui/webui_isolation.dart';
import 'package:astrbot_mobile_manager/screens/webui/webui_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Platform secure storage can write, read and erase test credentials',
    (tester) async {
      const storage = FlutterSecureStorage(
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.unlocked_this_device,
        ),
      );
      const key = 'integration.temporary';
      addTearDown(() => storage.delete(key: key));
      await storage.write(key: key, value: 'fixture-only');
      expect(await storage.read(key: key), 'fixture-only');
      await storage.delete(key: key);
      expect(await storage.read(key: key), isNull);
    },
  );

  testWidgets(
    'Native WebView keeps its session through a reconnect and clears it on reset',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final origin = Uri.parse('http://127.0.0.1:${server.port}/');
      var seedSession = true;
      server.listen((request) async {
        request.response.headers.contentType = ContentType.html;
        request.response.headers.set(
          HttpHeaders.cacheControlHeader,
          'no-store',
        );
        request.response.write('''
        <!doctype html>
        <form><input type="file"></form>
        <script>
          ${seedSession ? "localStorage.setItem('fixture', 'present');" : ''}
          ${seedSession ? "document.cookie = 'fixture=present; Path=/';" : ''}
          document.title = 'AstrBot fixture';
        </script>
        ''');
        await request.response.close();
      });

      final refresh = ValueNotifier(0);
      addTearDown(refresh.dispose);
      var pending = false;
      final isolation = WebUiIsolation(
        unmount: () => tester.pumpWidget(const SizedBox.shrink()),
        clearWebsiteData: WebUiScreen.clearWebsiteData,
        readPending: () async => pending,
        writePending: (value) async => pending = value,
      );
      Widget view(bool online) => MaterialApp(
        home: Scaffold(
          body: WebUiScreen(
            origin: origin,
            online: online,
            refresh: refresh,
            onRetire: isolation.retire,
          ),
        ),
      );
      PlatformWebViewWidgetCreationParams currentView() => tester
          .widget<WebViewWidget>(find.byType(WebViewWidget))
          .platform
          .params;
      Future<void> waitForPage(Future<String?> Function() title) async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (await title() != 'AstrBot fixture') {
          if (DateTime.now().isAfter(deadline)) {
            fail('The native WebView did not load the fixture');
          }
          await Future<void>.delayed(const Duration(milliseconds: 150));
          await tester.pump();
        }
      }

      await tester.pumpWidget(view(true));
      final browser = currentView().controller;
      await waitForPage(browser.getTitle);
      await browser.runJavaScript("history.pushState({}, '', '/settings');");
      await tester.pumpWidget(view(false));
      await tester.pumpWidget(view(true));
      final reconnected = currentView().controller;
      expect(reconnected, same(browser));
      final currentUrl = await browser.currentUrl();
      expect(Uri.parse(currentUrl!).path, '/settings');
      expect(
        (await browser.runJavaScriptReturningResult(
          "localStorage.getItem('fixture')",
        )).toString(),
        contains('present'),
      );

      seedSession = false;
      expect(await isolation.invalidate(), isTrue);
      await tester.pumpWidget(view(true));
      final reopened = currentView().controller;
      expect(reopened, isNot(same(browser)));
      await waitForPage(reopened.getTitle);
      final clean = await reopened.runJavaScriptReturningResult(
        "localStorage.getItem('fixture') === null && "
        "!document.cookie.includes('fixture=')",
      );
      expect(clean.toString(), 'true');
      expect(await isolation.invalidate(), isTrue);
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
