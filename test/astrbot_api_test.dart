// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astrbot_mobile_manager/core/api/astrbot_api.dart';
import 'package:astrbot_mobile_manager/core/api/dashboard_network.dart';
import 'package:astrbot_mobile_manager/core/ssh/ssh_connector.dart';
import 'package:astrbot_mobile_manager/core/storage/connection_store.dart';
import 'package:astrbot_mobile_manager/data/local/dashboard_database.dart';
import 'package:astrbot_mobile_manager/data/management/live_core_management_repository.dart';
import 'package:astrbot_mobile_manager/data/overview/diagnostic_archive.dart';
import 'package:astrbot_mobile_manager/data/overview/live_log_repository.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:astrbot_mobile_manager/services/connection_controller.dart';
import 'package:astrbot_mobile_manager/services/dashboard_auth.dart';
import 'package:astrbot_mobile_manager/services/dashboard_session.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

void main() {
  const profile = ConnectionProfile(host: 'example.org', username: 'ssh-user');
  late HttpServer dashboard;
  late ConnectionStore store;
  late _TestConnection connection;
  late DashboardNetwork network;
  late DashboardAuth auth;
  late AstrBotApi api;

  setUp(() async {
    dashboard = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    store = testStore();
    connection = _TestConnection(store)..attach(profile, dashboard.port);
    network = DashboardNetwork(connection);
    auth = DashboardAuth(store, network, profile.instanceId);
    await auth.restore();
    api = AstrBotApi(network, auth);
  });

  tearDown(() async {
    auth.dispose();
    network.dispose();
    connection.dispose();
    await dashboard.close(force: true);
  });

  test(
    'v1 login handles TOTP and only presents runtime data from the server',
    () async {
      final calls = <String>[];
      dashboard.listen((request) async {
        calls.add(request.uri.path);
        if (request.uri.path == '/api/v1/auth/setup-status') {
          expect(request.method, 'GET');
          await _reply(request, {
            'setup_required': false,
            'password_upgrade_required': false,
          });
        } else if (request.uri.path == '/api/v1/auth/login') {
          expect(request.method, 'POST');
          expect(request.headers.value('authorization'), isNull);
          final credentials =
              jsonDecode(await utf8.decoder.bind(request).join()) as Map;
          expect(credentials['username'], 'panel');
          expect(credentials['password'], 'test-only');
          if (credentials['code'] == '123456') {
            await _reply(request, {'token': 'fixture-token'});
          } else {
            await _reply(request, {'totp_required': true}, status: 401);
          }
        } else {
          expect(request.method, 'GET');
          expect(
            request.headers.value('authorization'),
            request.uri.path == '/api/v1/stats/start-time'
                ? isNull
                : 'Bearer fixture-token',
          );
          final sections = request.uri.queryParameters['sections'];
          final data = switch (request.uri.path) {
            '/api/v1/stats' when sections == 'process,system' => {
              'cpu_percent': 5,
              'memory': {'process': 128, 'system': 8192},
              'thread_count': 8,
              'system': {
                'uptime_seconds': 600,
                'cpu_percent': 21.5,
                'memory': {'used': 2147483648, 'total': 8589934592},
                'disk': null,
              },
            },
            '/api/v1/stats' => {
              'daily_usage': {
                'today': {'messages': 0, 'tokens': 920, 'active_sessions': 3},
                'yesterday': {'messages': 14, 'tokens': 345},
              },
              'message_time_series': [
                [1780000000, 6],
                [1780003600, 7],
              ],
            },
            '/api/v1/stats/start-time' => {'start_time': 1780000000},
            '/api/v1/stats/provider-tokens' => {
              'trend': {
                'total_series': [
                  [1780000000000, 24],
                  [1780003600000, 33],
                ],
              },
            },
            '/api/v1/bots/stats' => {
              'platforms': [
                {'id': 'work-chat', 'display_name': '微信', 'status': 'running'},
                {'id': 'telegram', 'status': 'error'},
              ],
            },
            '/api/v1/plugins' => [
              {'name': 'weather', 'activated': true, 'version': '1.0'},
              {'name': 'notes', 'activated': false},
            ],
            _ => null,
          };
          if (request.uri.path == '/api/v1/stats') {
            expect(sections, isIn(['daily_usage,messages', 'process,system']));
          }
          if (request.uri.path == '/api/v1/stats/provider-tokens') {
            expect(request.uri.queryParameters['days'], '1');
          }
          await _reply(request, data, status: data == null ? 503 : 200);
        }
      });

      await expectLater(
        auth.signIn('panel', 'test-only'),
        throwsA(_problem(AstrBotApiProblem.verificationRequired)),
      );
      expect(auth.authenticated, isFalse);
      await auth.signIn('panel', 'test-only', code: '123456');
      final snapshot = await api.fetchOverview();
      expect(snapshot.today.messages, 0);
      expect(snapshot.today.tokens, 920);
      expect(snapshot.today.activeSessions, 3);
      expect(snapshot.yesterday.messages, 14);
      expect(snapshot.startedAt?.millisecondsSinceEpoch, 1780000000000);
      expect(snapshot.messageSeries, [6, 7]);
      expect(snapshot.tokenSeries, [24, 33]);
      expect(snapshot.hostResources?.uptimeSeconds, 600);
      expect(snapshot.hostResources?.memory.used, 2147483648);
      expect(snapshot.hostResources?.disk, isNull);
      expect(snapshot.processResources?.memoryMib, 128);
      expect(snapshot.platforms?.map((item) => item.status), ['运行中', '异常']);
      expect(snapshot.providers, isNull);
      expect(snapshot.plugins?.map((item) => item.status), ['已启用', '已停用']);
      expect(calls, contains('/api/v1/providers'));
    },
  );

  test('Log history and SSE share the same records and deduplicate a replay', () async {
    const first = {
      'time': 1780000000.125,
      'level': 'INFO',
      'data': '\x1b[32m已启动\x1b[0m\n',
    };
    const second = {'time': 1780000001.5, 'level': 'ERROR', 'data': '模型超时'};
    dashboard.listen((request) async {
      switch (request.uri.path) {
        case '/api/v1/logs/history':
          await _reply(request, null, status: 405);
        case '/api/log-history':
          await _reply(request, {
            'logs': [first],
          });
        case '/api/v1/logs/live':
          await _reply(request, null, status: 405);
        case '/api/live-log':
          expect(request.headers.value('last-event-id'), '1780000000.125');
          expect(
            request.headers.value('authorization'),
            'Bearer fixture-token',
          );
          final response = request.response;
          response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          for (final row in [first, second]) {
            response.write(
              'id: ${row['time']}\ndata: ${jsonEncode({'type': 'log', ...row})}\n\n',
            );
          }
          await response.close();
        default:
          await _loginFixture(request);
      }
    });
    await auth.signIn('panel', 'test-only');
    final logs = LiveLogRepository(() => auth.sdk);
    addTearDown(logs.dispose);
    final received = Completer<void>();
    logs.addListener(() {
      if (logs.state.entries.length == 2 && !received.isCompleted) {
        received.complete();
      }
    });
    logs.bind(connection.channel, authorized: true, accountGeneration: 1);
    logs.setVisible(true);
    await received.future.timeout(const Duration(seconds: 5));
    logs.setVisible(false);
    expect(logs.state.entries.map((entry) => entry.message), ['已启动\n', '模型超时']);
    expect(logs.state.entries.last.level, 'ERROR');
    expect(logs.state.entries.last.at.millisecondsSinceEpoch, 1780000001500);
    logs.bind(null, authorized: false, accountGeneration: 2);
    expect(logs.state.entries, isEmpty);
  });

  test(
    'Live logs reconnect with the cursor and request a redacted ZIP',
    () async {
      const first = {'time': 1780000010, 'level': 'INFO', 'data': 'before'};
      const second = {'time': 1780000011, 'level': 'ERROR', 'data': 'after'};
      const backfill = {'time': 1780000010.5, 'level': 'WARN', 'data': 'gap'};
      final zip = base64Decode('UEsFBgAAAAAAAAAAAAAAAAAAAAAAAA==');
      final cursors = <String?>[];
      var historyReads = 0;
      dashboard.listen((request) async {
        switch (request.uri.path) {
          case '/api/v1/logs/history':
            historyReads++;
            await _reply(request, {
              'logs': [first, if (historyReads >= 3) backfill],
            });
          case '/api/v1/logs/live':
            cursors.add(request.headers.value('last-event-id'));
            final response = request.response;
            response.bufferOutput = false;
            response.headers.contentType = ContentType('text', 'event-stream');
            response.write(
              cursors.length == 1 ? ': fixture\n\n' : ': connected\n\n',
            );
            final row = cursors.length == 1 ? first : second;
            response.write(
              'id: ${row['time']}.0\ndata: ${jsonEncode(row)}\n\n',
            );
            if (cursors.length > 1) {
              response.write('data: {"type":"trace"}\n\n');
              await response.flush();
            } else {
              await response.close();
            }
          case '/api/v1/logs/export':
            expect(
              request.headers.value(HttpHeaders.acceptEncodingHeader),
              'identity',
            );
            expect(request.uri.queryParameters, {
              'redact': 'true',
              'start_time': '1780000010',
            });
            request.response.headers.contentType = ContentType(
              'application',
              'zip',
            );
            request.response.contentLength = zip.length;
            request.response.add(zip);
            await request.response.close();
          default:
            await _loginFixture(request);
        }
      });
      await auth.signIn('panel', 'test-only');
      final logs = LiveLogRepository(() => auth.sdk);
      addTearDown(logs.dispose);
      final complete = Completer<void>();
      logs.addListener(() {
        if (logs.state.entries.length == 3 && !complete.isCompleted) {
          complete.complete();
        }
      });
      logs.bind(connection.channel, authorized: true, accountGeneration: 1);
      logs.setVisible(true);
      await complete.future.timeout(const Duration(seconds: 5));
      expect(cursors, ['1780000010.0', '1780000010.0']);
      expect(logs.state.entries.map((row) => row.message), [
        'before',
        'gap',
        'after',
      ]);
      final cache = await Directory.systemTemp.createTemp('diagnostics-test-');
      addTearDown(() => cache.delete(recursive: true));
      final progress = <DiagnosticArchiveProgress>[];
      await withDiagnosticArchive(
        cache: cache,
        download: (options) => logs.exportArchive(1780000010, options),
        cancellation: CancelToken(),
        onProgress: progress.add,
        save: (file) async => expect(await file.readAsBytes(), zip),
      );
      expect(progress.last, (received: zip.length, total: zip.length));
      expect(await cache.list().toList(), isEmpty);
      logs.setVisible(false);
      expect(logs.state.entries, hasLength(3));
      logs.bind(connection.channel, authorized: true, accountGeneration: 2);
      expect(logs.state.entries, isEmpty);
    },
  );

  test(
    'Diagnostic deadline cancels the request before archive headers arrive',
    () async {
      final requested = Completer<void>();
      final release = Completer<void>();
      addTearDown(() => release.complete());
      dashboard.listen((request) async {
        if (request.uri.path != '/api/v1/logs/export') {
          await _loginFixture(request);
          return;
        }
        requested.complete();
        await release.future;
      });

      await auth.signIn('panel', 'test-only');
      final logs = LiveLogRepository(() => auth.sdk);
      addTearDown(logs.dispose);
      final cache = await Directory.systemTemp.createTemp('diagnostics-test-');
      addTearDown(() => cache.delete(recursive: true));

      final finished = expectLater(
        withDiagnosticArchive(
          cache: cache,
          download: (options) => logs.exportArchive(null, options),
          cancellation: CancelToken(),
          timeout: const Duration(milliseconds: 700),
          onProgress: (_) =>
              fail('The server did not send any archive headers'),
          save: (_) async => fail('A timed-out archive cannot be saved'),
        ),
        throwsA(DiagnosticArchiveFailure.timedOut),
      );
      await requested.future.timeout(const Duration(seconds: 5));
      await finished.timeout(const Duration(seconds: 5));
      expect(await cache.list().toList(), isEmpty);
    },
  );

  test(
    'Live log buffers retain the newest entries within both limits',
    () async {
      final large = 'a' * (2200 * 1024);
      final oversized = 'b' * (4 * 1024 * 1024);
      var historyReads = 0;
      final exhausted = Completer<void>();
      var loadComplete = Completer<void>();
      dashboard.listen((request) async {
        switch (request.uri.path) {
          case '/api/v1/logs/history':
            historyReads++;
            await _reply(request, {
              'logs': [
                if (historyReads == 3)
                  {'time': 6002, 'level': 'INFO', 'data': oversized}
                else if (historyReads == 2) ...[
                  {'time': 6000, 'level': 'INFO', 'data': large},
                  {'time': 6001, 'level': 'INFO', 'data': large},
                ] else
                  for (var time = 5002; time > 0; time--)
                    {'time': time, 'level': 'INFO', 'data': '$time'},
              ],
            });
          case '/api/v1/logs/live':
            request.response.headers.contentType = ContentType(
              'text',
              'event-stream',
            );
            request.response.write(': fixture\n\n');
            await request.response.flush();
            await exhausted.future;
          default:
            await _loginFixture(request);
        }
      });
      await auth.signIn('panel', 'test-only');
      final logs = LiveLogRepository(() => auth.sdk);
      addTearDown(logs.dispose);
      addTearDown(exhausted.complete);
      logs.addListener(() {
        if (!logs.state.historyLoading && !loadComplete.isCompleted) {
          loadComplete.complete();
        }
      });
      logs.bind(connection.channel, authorized: true, accountGeneration: 1);
      loadComplete = Completer<void>();
      logs.setVisible(true);
      await loadComplete.future.timeout(const Duration(seconds: 10));
      final firstBuffer = logs.state.entries;
      expect(firstBuffer, hasLength(5000));
      expect(firstBuffer.first.message, '3');
      expect(firstBuffer.last.message, '5002');
      expect(identical(logs.state.entries, firstBuffer), isTrue);

      loadComplete = Completer<void>();
      logs.reload();
      await loadComplete.future.timeout(const Duration(seconds: 10));
      expect(logs.state.entries, hasLength(1));
      expect(logs.state.entries.single.message, large);
      expect(logs.state.entries.single.at.millisecondsSinceEpoch, 6001000);
      loadComplete = Completer<void>();
      logs.reload();
      await loadComplete.future.timeout(const Duration(seconds: 10));
      expect(logs.state.hasOversizedEntries, isTrue);
      expect(logs.state.entries.single.at.millisecondsSinceEpoch, 6001000);
      expect(firstBuffer.first.message, '3');
      logs.setVisible(false);
    },
  );

  test('API rejects setup, redirects and expired authorization', () async {
    var needsSetup = true;
    var redirected = false;
    var loginCalls = 0;
    dashboard.listen((request) async {
      switch (request.uri.path) {
        case '/api/v1/auth/setup-status':
          await _reply(request, {'setup_required': needsSetup});
        case '/api/v1/auth/login':
          loginCalls++;
          await _reply(request, {'token': 'fixture-token'});
        case '/api/v1/stats':
          if (redirected) {
            await _reply(request, {}, status: 401);
          } else {
            request.response.headers.set('location', '/outside');
            await _reply(request, {}, status: 302);
          }
        case '/outside':
          fail('The API token must not follow a redirect');
        default:
          await _reply(request, {}, status: 404);
      }
    });
    await expectLater(
      auth.signIn('panel', 'test-only'),
      throwsA(_problem(AstrBotApiProblem.setupRequired)),
    );
    expect(loginCalls, 0);
    needsSetup = false;
    await auth.signIn('panel', 'test-only');
    await expectLater(
      api.fetchOverview(),
      throwsA(_problem(AstrBotApiProblem.unsupported)),
    );
    redirected = true;
    await expectLater(
      api.fetchOverview(),
      throwsA(_problem(AstrBotApiProblem.expired)),
    );
    expect(auth.authenticated, isFalse);
    expect(await store.readDashboardCredential(profile.instanceId), isNull);
    await expectLater(
      network.read(
        connection.channel!,
        '/../../outside',
        method: DashboardMethod.get,
      ),
      throwsA(_problem(AstrBotApiProblem.unsupported)),
    );
  });

  test('Authenticated writes and chat streaming use the v1 API', () async {
    var settingsChanged = false;
    dashboard.listen((request) async {
      switch (request.uri.path) {
        case '/api/v1/auth/setup-status':
          await _reply(request, {'setup_required': false});
        case '/api/v1/auth/login':
          await _reply(request, {'token': 'fixture-token'});
        case '/api/v1/providers/enabled':
          expect(request.method, 'PATCH');
          expect(
            request.headers.value('authorization'),
            'Bearer fixture-token',
          );
          expect(jsonDecode(await utf8.decoder.bind(request).join()), {
            'provider_id': 'model/vendor?variant',
            'enabled': false,
          });
          settingsChanged = true;
          await _reply(request, {});
        case '/api/v1/chat':
          expect(request.method, 'POST');
          expect(
            request.headers.value('authorization'),
            'Bearer fixture-token',
          );
          expect(
            request.headers.value('accept'),
            'text/event-stream, application/json',
          );
          expect(jsonDecode(await utf8.decoder.bind(request).join()), {
            'session_id': 'session-1',
            'message': [
              {'type': 'plain', 'text': '你好'},
            ],
            'enable_streaming': true,
          });
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          request.response.write(
            ': heartbeat\r\n\r\ndata: {"type":"plain",\r\ndata: "data":"答复"}\r\n\r\n',
          );
          await request.response.flush();
          request.response.write('data: {"type":"end"}\n\n');
          await request.response.close();
        default:
          await _reply(request, {}, status: 404);
      }
    });
    await auth.signIn('panel', 'test-only');
    await api.verifiedSdk.setProviderEnabledById(
      body: SetProviderEnabledByIdBody(
        providerId: 'model/vendor?variant',
        enabled: false,
      ),
    );
    expect(settingsChanged, isTrue);
    final events = await api.verifiedSdk
        .sendChatMessage(
          body: ChatRequest(
            sessionId: 'session-1',
            message: [MessagePart(typeValue: 'plain', text: '你好')],
            enableStreaming: true,
          ),
        )
        .map((event) => event.decodeJson())
        .toList();
    expect(events, [
      {'type': 'plain', 'data': '答复'},
      {'type': 'end'},
    ]);
  });

  test(
    'A cold session validates its own token after the SSH port changes',
    () async {
      dashboard.listen(_loginFixture);
      await auth.signIn('panel', 'test-only');
      await connection.disconnect();
      expect(auth.authenticated, isTrue);
      auth.dispose();
      auth = DashboardAuth(store, network, profile.instanceId);
      await store.writePin(profile.sshEndpoint, 'fixture-host-key');
      await auth.restore(sshEndpoint: profile.sshEndpoint);
      expect(auth.authenticated, isFalse);
      expect(auth.hasSavedSession, isTrue);
      expect(auth.cacheIdentity, (
        username: 'panel',
        hostPin: 'fixture-host-key',
      ));
      expect(auth.verifiedOnChannel, isFalse);

      final replacement = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => replacement.close(force: true));
      replacement.listen((request) async {
        expect(request.uri.path, '/api/v1/stats/version');
        expect(request.headers.value('authorization'), 'Bearer fixture-token');
        await _reply(request, {'version': '4.30.3'});
      });
      final restored = _whenChanged(auth, () => auth.authenticated);
      connection.attach(profile, replacement.port);
      await restored;
      expect(auth.username, 'panel');
      expect(auth.verifiedOnChannel, isTrue);
      await auth.signOut();
      expect(auth.cacheIdentity, isNull);
      expect(await store.readDashboardCredential(profile.instanceId), isNull);
    },
  );

  test(
    'SSH account changes and both sign-out paths reset the embedded WebUI',
    () async {
      final logoutReceived = Completer<void>();
      final finishLogout = Completer<void>();
      dashboard.listen((request) async {
        switch (request.uri.path) {
          case '/api/v1/auth/logout':
            logoutReceived.complete();
            await finishLogout.future;
            await _reply(request, {});
          case '/api/v1/stats/version':
            await _reply(request, {'version': '4.30.3'});
          default:
            await _loginFixture(request);
        }
      });
      await store.writePin(profile.sshPinKey, connection.verifiedHostPin!);
      await store.saveDashboardCredential(
        profile.instanceId,
        DashboardCredential(
          username: 'first',
          token: 'first-fixture-token',
          hostPin: connection.verifiedHostPin!,
        ),
      );
      final database = DashboardDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      var resets = 0;
      final session = DashboardSession(
        connection,
        network,
        profile,
        database,
        clearEmbeddedWebUi: () async {
          resets++;
        },
      );
      addTearDown(session.dispose);
      await _whenChanged(session, () => session.verifiedChannel != null);
      expect(session.username, 'first');
      expect(resets, 0);

      final channel = connection.channel;
      final signOut = session.signOutFromSettings();
      await logoutReceived.future.timeout(const Duration(seconds: 5));
      expect(resets, 1);
      finishLogout.complete();
      await signOut;
      expect(session.authenticated, isFalse);

      await session.signIn('second', 'test-only');
      expect(session.username, 'second');
      expect(connection.channel, channel);
      expect(resets, 2);

      await session.signOut();
      expect(resets, 3);
    },
  );

  test(
    'SDK scopes Developer API Keys and leaves the Dashboard token separate',
    () async {
      var calls = 0;
      dashboard.listen((request) async {
        if (request.uri.path != '/api/v1/config-profiles') {
          await _loginFixture(request);
          return;
        }
        calls++;
        final key = request.headers.value('x-api-key');
        final bearer = request.headers.value('authorization');
        switch ((key, bearer)) {
          case ('fixture-api-key', null):
            await _reply(request, {'identity': 'developer'});
          case (null, 'Bearer fixture-token'):
            await _reply(request, {'identity': 'dashboard'});
          default:
            await _reply(request, {}, status: 401);
        }
      });
      const options = ApiCallOptions(developerApiKey: 'fixture-api-key');
      await auth.signIn('panel', 'test-only');
      final sdk = api.verifiedSdk;
      expect(await sdk.listConfigProfiles(options: options), {
        'identity': 'developer',
      });
      await expectLater(
        sdk.getStats(options: options),
        throwsA(_problem(AstrBotApiProblem.denied)),
      );
      expect(await sdk.listConfigProfiles(), {'identity': 'dashboard'});
      expect(calls, 2);
      expect(auth.authenticated, isTrue);
    },
  );

  test('Live management round trips dynamic config and retains login on a TOTP challenge', () async {
    const original = {
      'timezone': 'UTC',
      'plugin_options': {
        'revision': 4,
        'custom': [true, null],
      },
    };
    final attempts = <Map<String, dynamic>>[];
    dashboard.listen((request) async {
      if (request.uri.path != '/api/v1/system-config') {
        await _loginFixture(request);
        return;
      }
      expect(request.headers.value('authorization'), 'Bearer fixture-token');
      if (request.method == 'GET') {
        await _reply(request, {
          'config': original,
          'metadata': {
            'system': {
              'metadata': {
                'general': {
                  'items': {
                    'plugin_options.revision': {'type': 'int'},
                  },
                },
              },
            },
          },
        });
      } else {
        expect(request.method, 'PUT');
        attempts.add(
          jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>,
        );
        if (request.headers.value('x-2fa-code') != '123456') {
          await _reply(request, {'totp_required': true}, status: 401);
        } else {
          await _reply(request, {});
        }
      }
    });

    await auth.signIn('panel', 'test-only');
    final repository = LiveCoreManagementRepository(() => api.verifiedSdk);
    final editor = await repository.system();
    expect(editor.values, original);
    expect(editor.schema, {
      'system': {
        'metadata': {
          'general': {
            'items': {
              'plugin_options.revision': {'type': 'int'},
            },
          },
        },
      },
    });
    final edited = {...editor.values, 'timezone': 'Asia/Hong_Kong'};
    await expectLater(
      repository.writeConfig(edited),
      throwsA(_problem(AstrBotApiProblem.verificationRequired)),
    );
    expect(attempts, [edited]);
    expect(auth.authenticated, isTrue);
    await api.verifiedSdk.json(
      AstrBotOperation.updateSystemConfig,
      body: edited,
      contentType: 'application/json',
      headers: const {'X-2FA-Code': '123456'},
      options: managementWrite,
    );
    expect(attempts, [edited, edited]);
  });

  test(
    'A new host fingerprint discards a saved token before any request',
    () async {
      dashboard.listen(_loginFixture);
      await auth.signIn('panel', 'test-only');
      final replacement = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => replacement.close(force: true));
      replacement.listen(
        (request) => fail('No token may reach the new host key'),
      );
      connection.attach(profile, replacement.port, pin: 'different-key');
      expect(auth.authenticated, isFalse);
      expect(await store.readDashboardCredential(profile.instanceId), isNull);
    },
  );

  test('A generation change only replays explicitly safe reads', () async {
    final received = List.generate(3, (_) => Completer<void>());
    dashboard.listen((request) async {
      final index = switch (request.uri.path) {
        '/api/v1/stats' => 0,
        '/api/v1/chat/sessions/new' => 1,
        '/api/v1/system/restart' => 2,
        _ => null,
      };
      if (index == null) {
        await _loginFixture(request);
      } else {
        received[index].complete();
      }
    });
    await auth.signIn('panel', 'test-only');
    final read = auth.sdk.getStats();
    final creation = expectLater(
      auth.sdk.createChatSession(
        options: const ApiCallOptions(retryOnReconnect: false),
      ),
      throwsA(_problem(AstrBotApiProblem.unavailable)),
    );
    final mutation = expectLater(
      auth.sdk.restartCore(),
      throwsA(_problem(AstrBotApiProblem.unavailable)),
    );
    await Future.wait(received.map((request) => request.future));

    final replacement = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => replacement.close(force: true));
    replacement.listen((request) async {
      expect(request.headers.value('authorization'), 'Bearer fixture-token');
      switch (request.uri.path) {
        case '/api/v1/stats/version':
          await _reply(request, {'version': '4.30.3'});
        case '/api/v1/stats':
          await _reply(request, {'source': 'replacement'});
        default:
          fail('Unexpected replay of ${request.uri.path}');
      }
    });
    connection.attach(profile, replacement.port);
    expect((await read).toJson(), {'source': 'replacement'});
    await Future.wait([creation, mutation]);
  });

  test(
    'Switching instances cancels reads and keeps credentials isolated',
    () async {
      final received = Completer<void>();
      dashboard.listen((request) async {
        if (request.uri.path == '/api/v1/stats') {
          received.complete();
        } else {
          await _loginFixture(request);
        }
      });
      await auth.signIn('panel', 'test-only');
      final read = expectLater(
        auth.sdk.getStats(),
        throwsA(_problem(AstrBotApiProblem.unavailable)),
      );
      await received.future;

      const other = ConnectionProfile(
        host: 'example.org',
        username: 'different-user',
      );
      final replacement = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => replacement.close(force: true));
      replacement.listen(
        (_) => fail('The other instance cannot receive the old request'),
      );
      connection.attach(other, replacement.port);
      await read;
      expect(await store.readDashboardCredential(other.instanceId), isNull);
      expect(
        (await store.readDashboardCredential(profile.instanceId))?.token,
        'fixture-token',
      );
    },
  );
}

class _TestConnection extends ConnectionController {
  _TestConnection(ConnectionStore store) : super(store, SshConnector(store));

  int _generation = 0;
  String _pin = 'fixture-host-key';

  @override
  bool get connectionRequested => phase != ConnectionPhase.idle;

  @override
  String? get verifiedHostPin => channel == null ? null : _pin;

  @override
  ConnectionChannel? get channel => phase == ConnectionPhase.connected
      ? (
          instanceId: profile!.instanceId,
          address: uri!,
          generation: _generation,
          certificateFingerprint: null,
        )
      : null;

  void attach(ConnectionProfile selected, int port, {String? pin}) {
    profile = selected;
    uri = Uri(scheme: 'http', host: '127.0.0.1', port: port);
    phase = ConnectionPhase.connected;
    _generation++;
    if (pin != null) _pin = pin;
    notifyListeners();
  }
}

Future<void> _whenChanged(Listenable source, bool Function() predicate) async {
  final done = Completer<void>();
  void check() {
    if (predicate() && !done.isCompleted) done.complete();
  }

  source.addListener(check);
  try {
    check();
    await done.future.timeout(const Duration(seconds: 5));
  } finally {
    source.removeListener(check);
  }
}

Future<void> _loginFixture(HttpRequest request) => switch (request.uri.path) {
  '/api/v1/auth/setup-status' => _reply(request, {'setup_required': false}),
  '/api/v1/auth/login' => _reply(request, {'token': 'fixture-token'}),
  _ => _reply(request, {}, status: 404),
};

Matcher _problem(AstrBotApiProblem problem) => isA<AstrBotApiException>()
    .having((error) => error.problem, 'problem', problem);

Future<void> _reply(
  HttpRequest request,
  Object? data, {
  int status = 200,
}) async {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(
    jsonEncode({'status': status == 200 ? 'ok' : 'error', 'data': data}),
  );
  await request.response.close();
}
