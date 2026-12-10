// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astrbot_mobile_manager/app.dart';
import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/core/api/dashboard_network.dart';
import 'package:astrbot_mobile_manager/core/ssh/ssh_connector.dart';
import 'package:astrbot_mobile_manager/core/storage/connection_store.dart';
import 'package:astrbot_mobile_manager/data/local/dashboard_database.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/mobile_ui/connected/live_dashboard.dart';
import 'package:astrbot_mobile_manager/models/connection_problem.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:astrbot_mobile_manager/services/connection_controller.dart';
import 'package:astrbot_mobile_manager/services/dashboard_session.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

void main() {
  testWidgets(
    'Live appearance survives a server switch and restart independently of iOS',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const events = MethodChannel('app.astrbotmobile/preview_transparency');
      messenger.setMockMethodCallHandler(events, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(events, null));
      await tester.binding.setSurfaceSize(const Size(460, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = testStore();
      const reduceTransparencyKey = 'ui.reduceTransparency';
      await store.preferences.setString('ui.theme', 'dark');
      final (primary, secondary) = (await tester.runAsync(() async {
        final first = await _dashboard('primary', 0);
        final second = await _dashboard('secondary', 0);
        return (
          _directProfile('primary', first.port),
          _directProfile('secondary', second.port),
        );
      }))!;
      await store.save(primary, null);
      await store.save(secondary, null, activate: false);

      final toggle = find.byKey(const ValueKey('reduce-transparency'));
      CupertinoSwitch transparencySwitch() => tester.widget(toggle);
      PreviewChrome chrome() => PreviewChrome.of(tester.element(toggle));

      Future<void> systemTransparency(bool value) async {
        await messenger.handlePlatformMessage(
          events.name,
          const StandardMethodCodec().encodeSuccessEnvelope(value),
          (_) {},
        );
        await tester.pumpAndSettle();
      }

      Future<void> waitForServer(ConnectionProfile profile) async {
        final dashboard = find.byWidgetPredicate(
          (widget) =>
              widget is LiveDashboard &&
              widget.session.profile.instanceId == profile.instanceId &&
              widget.session.online,
        );
        final timer = Stopwatch()..start();
        while (dashboard.evaluate().isEmpty &&
            timer.elapsed < const Duration(seconds: 5)) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
          await tester.pump();
        }
        expect(dashboard, findsOneWidget);
      }

      Future<void> startApp(ConnectionProfile profile) async {
        await tester.pumpWidget(AstrBotMobileApp(store: store));
        await waitForServer(profile);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-更多')));
        await tester.pumpAndSettle();
      }

      await tester.runAsync(
        () => HttpOverrides.runWithHttpOverrides(
          () async {
            await startApp(primary);
            expect(chrome().theme, PreviewTheme.dark);
            await systemTransparency(true);
            expect(transparencySwitch().value, isTrue);
            expect(transparencySwitch().onChanged, isNull);
            expect(
              await store.preferences.getBool(reduceTransparencyKey),
              isNull,
            );
            await systemTransparency(false);
            expect(transparencySwitch().value, isFalse);
            await tester.tap(toggle);
            await tester.pumpAndSettle();
            expect(chrome().reduceTransparency, isTrue);
            expect(
              await store.preferences.getBool(reduceTransparencyKey),
              isTrue,
            );

            await tester.tap(find.text('服务器'));
            await tester.pumpAndSettle();
            await tester.tap(find.text(secondary.displayName));
            await tester.pumpAndSettle();
            await tester.tap(find.text('切换并连接'));
            await waitForServer(secondary);
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('tab-更多')));
            await tester.pumpAndSettle();
            await systemTransparency(false);
            expect(transparencySwitch().value, isTrue);
            expect(chrome().reduceTransparency, isTrue);

            await tester.pumpWidget(const SizedBox.shrink());
            await startApp(secondary);
            await systemTransparency(false);
            expect(chrome().theme, PreviewTheme.dark);
            expect(transparencySwitch().value, isTrue);
            await tester.tap(toggle);
            await tester.pumpAndSettle();
            expect(transparencySwitch().value, isFalse);
            expect(
              await store.preferences.getBool(reduceTransparencyKey),
              isFalse,
            );
            await tester.pumpWidget(const SizedBox.shrink());
          },
          _LoopbackTransport({primary.address!.port, secondary.address!.port}),
        ),
      );
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );

  test(
    'Direct connection requires an AstrBot API response without credentials',
    () async {
      final requests = <String>[];
      var redirect = false;
      var html = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        expect(request.headers.value('authorization'), isNull);
        requests.add(request.uri.path);
        if (redirect) {
          request.response.statusCode = HttpStatus.found;
          request.response.headers.set(
            HttpHeaders.locationHeader,
            '/unexpected',
          );
          await request.response.close();
        } else if (html) {
          request.response.headers.contentType = ContentType.html;
          request.response.write('<html>Dashboard</html>');
          await request.response.close();
        } else if (request.uri.path == '/api/v1/auth/setup-status') {
          await _reply(request, {}, status: 404);
        } else {
          expect(request.uri.path, '/api/auth/setup-status');
          await _reply(request, {'setup_required': true});
        }
      });

      final store = testStore();
      final controller = ConnectionController(store, SshConnector(store));
      addTearDown(controller.dispose);
      final profile = _directProfile('local', server.port);
      await HttpOverrides.runWithHttpOverrides(() async {
        await controller.start(profile);
        expect(
          controller.channel?.address,
          profile.address!.replace(path: '/'),
        );
        expect(controller.verifiedHostPin, profile.directTrust);
        expect(requests, [
          '/api/v1/auth/setup-status',
          '/api/auth/setup-status',
        ]);

        redirect = true;
        requests.clear();
        await controller.start(profile);
        expect(controller.phase, ConnectionPhase.error);
        expect(controller.problem, ConnectionProblem.invalidDashboard);
        expect(controller.channel, isNull);
        expect(requests, ['/api/v1/auth/setup-status']);

        redirect = false;
        html = true;
        requests.clear();
        await controller.start(profile);
        expect(controller.phase, ConnectionPhase.error);
        expect(controller.problem, ConnectionProblem.invalidDashboard);
        expect(controller.channel, isNull);
        expect(requests, ['/api/v1/auth/setup-status']);
      }, _LoopbackTransport({server.port}));
    },
  );

  test('Backgrounded direct connection and health probes are replaced on foreground', () async {
    final connectProbeStarted = Completer<void>();
    final healthProbeStarted = Completer<void>();
    final release = Completer<void>();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      await server.close(force: true);
    });
    var probes = 0;
    server.listen((request) async {
      final probe = ++probes;
      if (probe == 1 || probe == 3) {
        (probe == 1 ? connectProbeStarted : healthProbeStarted).complete();
        await release.future;
        return;
      }
      await _reply(request, {'setup_required': false});
    });
    final store = testStore();
    final controller = ConnectionController(store, SshConnector(store));
    addTearDown(controller.dispose);
    final profile = _directProfile('local', server.port);

    await HttpOverrides.runWithHttpOverrides(() async {
      final first = controller.start(profile);
      await connectProbeStarted.future.timeout(const Duration(seconds: 3));
      expect(controller.phase, ConnectionPhase.connecting);

      await controller.setForeground(false);
      expect(controller.phase, ConnectionPhase.retrying);
      expect(controller.connectionRequested, isTrue);
      await controller.setForeground(true).timeout(const Duration(seconds: 3));
      await first.timeout(const Duration(seconds: 3));
      expect(controller.phase, ConnectionPhase.connected);
      expect(probes, 2);
      expect(controller.profile, same(profile));

      final healthyChannel = controller.channel;
      await controller.setForeground(false);
      final firstResume = controller.setForeground(true);
      await healthProbeStarted.future.timeout(const Duration(seconds: 3));
      await controller.setForeground(false);
      await controller.setForeground(true).timeout(const Duration(seconds: 3));
      await firstResume.timeout(const Duration(seconds: 3));
      expect(controller.channel, healthyChannel);
      expect(probes, 4);

      await controller.setForeground(false);
      await controller.disconnect();
      await controller.setForeground(true);
      expect(controller.phase, ConnectionPhase.idle);
      expect(controller.connectionRequested, isFalse);
      expect(controller.profile, same(profile));
      expect(probes, 4);
    }, _LoopbackTransport({server.port}));
  });

  test('Direct foreground recovery restores the tab and draft; switching servers isolates tokens and SQLite data', () async {
    var failNextProbe = false;
    final primary = await _dashboard(
      'primary-token',
      17,
      probeStatus: () {
        if (!failNextProbe) return HttpStatus.ok;
        failNextProbe = false;
        return HttpStatus.serviceUnavailable;
      },
    );
    final secondary = await _dashboard('secondary-token', 42);
    final firstProfile = _directProfile('primary', primary.port);
    final secondProfile = _directProfile('secondary', secondary.port);
    final store = testStore();
    await store.save(firstProfile, null);
    await store.save(secondProfile, null, activate: false);
    await store.saveDashboardCredential(
      firstProfile.instanceId,
      DashboardCredential(
        username: 'panel',
        token: 'primary-token',
        hostPin: firstProfile.directTrust!,
      ),
    );
    await store.saveDashboardCredential(
      secondProfile.instanceId,
      DashboardCredential(
        username: 'panel',
        token: 'secondary-token',
        hostPin: secondProfile.directTrust!,
      ),
    );
    final controller = ConnectionController(store, SshConnector(store));
    addTearDown(controller.dispose);
    final network = DashboardNetwork(controller);
    addTearDown(network.dispose);
    final database = DashboardDatabase(NativeDatabase.memory());
    addTearDown(database.close);

    await HttpOverrides.runWithHttpOverrides(() async {
      await controller.start((await store.readServers()).active!);
      final first = DashboardSession(
        controller,
        network,
        firstProfile,
        database,
      );
      addTearDown(first.dispose);
      await _waitForVerified(first);
      await first.overviewRepository.refresh(force: true);
      expect(first.overview?.messages, 17);
      final generation = first.verifiedChannel!.generation;
      final firstSdk = first.scopedSdk();
      first.selectTab(1);
      first.writeChatDraft('same-chat', 'primary draft');

      first.suspend();
      await controller.setForeground(false);
      expect(first.verifiedChannel, isNull);
      expect(first.overviewRepository.state.cached, isTrue);
      expect(first.overview?.messages, 17);
      expect(firstSdk, throwsA(_problem(AstrBotApiProblem.unavailable)));

      final intent = controller.connectionIntent;
      failNextProbe = true;
      await first
          .resume(controller.setForeground(true))
          .timeout(const Duration(seconds: 3));
      expect(first.verifiedChannel!.generation, greaterThan(generation));
      expect(controller.connectionIntent, intent);
      expect(firstSdk().instanceId, firstProfile.instanceId);
      expect(first.selectedTab, 1);
      expect(first.readChatDraft('same-chat'), 'primary draft');

      await store.selectServer(secondProfile.instanceId);
      await controller.start((await store.readServers()).active!);
      expect(firstSdk, throwsA(_problem(AstrBotApiProblem.unavailable)));
      final second = DashboardSession(
        controller,
        network,
        secondProfile,
        database,
        clearEmbeddedWebUi: () async {
          fail(
            'Direct connection sign-out must not clear embedded website data',
          );
        },
      );
      addTearDown(second.dispose);
      await _waitForVerified(second);
      await second.overviewRepository.refresh(force: true);
      expect(second.readChatDraft('same-chat'), isEmpty);
      expect(second.overview?.messages, 42);

      second.selectTab(3);
      await second.signOut();
      expect(second.selectedTab, 0);
      final firstScope = accountScope(
        firstProfile.instanceId,
        'panel',
        firstProfile.directTrust!,
      );
      final secondScope = accountScope(
        secondProfile.instanceId,
        'panel',
        secondProfile.directTrust!,
      );
      expect(
        await database.watchResourceParts(firstScope, 'overview.v1').first,
        isNotEmpty,
      );
      expect(
        await database.watchResourceParts(secondScope, 'overview.v1').first,
        isEmpty,
      );
      expect(
        (await store.readDashboardCredential(firstProfile.instanceId))?.token,
        'primary-token',
      );
      expect(
        await store.readDashboardCredential(secondProfile.instanceId),
        isNull,
      );
    }, _LoopbackTransport({primary.port, secondary.port}));
  });
}

ConnectionProfile _directProfile(String id, int port) =>
    ConnectionProfile.direct(
      id: id,
      name: id,
      method: ConnectionMethod.localHttp,
      address: Uri.parse('http://192.168.42.1:$port'),
    );

class _LoopbackTransport extends HttpOverrides {
  _LoopbackTransport(this.ports);

  final Set<int> ports;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (url, proxyHost, proxyPort) {
          expect(url.host, '192.168.42.1');
          expect(ports, contains(url.port));
          expect(proxyHost, isNull);
          return Socket.startConnect(InternetAddress.loopbackIPv4, url.port);
        };
}

Future<HttpServer> _dashboard(
  String token,
  int messageCount, {
  int Function()? probeStatus,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final bearer = request.headers.value('authorization');
    if (request.uri.path == '/api/v1/auth/setup-status') {
      expect(bearer, isNull);
      await _reply(request, {
        'setup_required': false,
      }, status: probeStatus?.call() ?? HttpStatus.ok);
    } else if (request.uri.path == '/api/v1/stats/version') {
      expect(bearer, 'Bearer $token');
      await _reply(request, {'version': '4.30.3'});
    } else if (request.uri.path == '/api/v1/stats' &&
        request.uri.queryParameters['sections'] == 'daily_usage,messages') {
      expect(bearer, 'Bearer $token');
      await _reply(request, {
        'daily_usage': {
          'today': {
            'messages': messageCount,
            'tokens': 5,
            'active_sessions': 1,
          },
        },
        'message_time_series': [
          [1780000000, messageCount],
        ],
      });
    } else {
      if (bearer != null) expect(bearer, 'Bearer $token');
      await _reply(request, {}, status: 404);
    }
  });
  return server;
}

Future<void> _waitForVerified(DashboardSession session) async {
  final ready = Completer<void>();
  void check() {
    if (session.verifiedChannel != null && !ready.isCompleted) ready.complete();
  }

  session.addListener(check);
  try {
    check();
    await ready.future.timeout(const Duration(seconds: 5));
  } finally {
    session.removeListener(check);
  }
}

Matcher _problem(AstrBotApiProblem problem) => isA<AstrBotApiException>()
    .having((error) => error.problem, 'problem', problem);

Future<void> _reply(
  HttpRequest request,
  Object data, {
  int status = 200,
}) async {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(
    jsonEncode({'status': status == 200 ? 'ok' : 'error', 'data': data}),
  );
  await request.response.close();
}
