// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/core/api/dashboard_network.dart';
import 'package:astrbot_mobile_manager/core/ssh/ssh_connector.dart';
import 'package:astrbot_mobile_manager/core/storage/connection_store.dart';
import 'package:astrbot_mobile_manager/data/local/dashboard_database.dart';
import 'package:astrbot_mobile_manager/models/connection_problem.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:astrbot_mobile_manager/services/connection_controller.dart';
import 'package:astrbot_mobile_manager/services/dashboard_session.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

void main() {
  test('Direct connection uses the unauthenticated legacy probe and rejects redirects', () async {
    final requests = <String>[];
    var redirect = false;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      expect(request.headers.value('authorization'), isNull);
      requests.add(request.uri.path);
      if (redirect) {
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(HttpHeaders.locationHeader, '/unexpected');
        await request.response.close();
      } else if (request.uri.path == '/api/v1/auth/setup-status') {
        await _reply(request, {}, status: 404);
      } else {
        expect(request.uri.path, '/api/auth/setup-status');
        await _reply(request, {'setup_required': false});
      }
    });

    final store = testStore();
    final controller = ConnectionController(store, SshConnector(store));
    addTearDown(controller.dispose);
    final profile = _directProfile('local', server.port);
    await HttpOverrides.runWithHttpOverrides(() async {
      await controller.start(profile);
      expect(controller.channel?.address, profile.address!.replace(path: '/'));
      expect(controller.verifiedHostPin, profile.directTrust);
      expect(requests, ['/api/v1/auth/setup-status', '/api/auth/setup-status']);

      redirect = true;
      requests.clear();
      await controller.start(profile);
      expect(controller.phase, ConnectionPhase.error);
      expect(controller.problem, ConnectionProblem.invalidDashboard);
      expect(controller.channel, isNull);
      expect(requests, ['/api/v1/auth/setup-status']);
    }, _LoopbackTransport({server.port}));
  });

  test('Direct reconnect restores the tab and draft; switching servers isolates tokens and SQLite data', () async {
    final primary = await _dashboard('primary-token', 17);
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
      await controller.disconnect();
      expect(first.verifiedChannel, isNull);
      expect(first.overviewRepository.state.cached, isTrue);
      expect(first.overview?.messages, 17);
      expect(firstSdk, throwsA(_problem(AstrBotApiProblem.unavailable)));

      await first.resume(controller.start(firstProfile));
      expect(first.verifiedChannel!.generation, greaterThan(generation));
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

Future<HttpServer> _dashboard(String token, int messageCount) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final bearer = request.headers.value('authorization');
    if (request.uri.path == '/api/v1/auth/setup-status') {
      expect(bearer, isNull);
      await _reply(request, {'setup_required': false});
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
