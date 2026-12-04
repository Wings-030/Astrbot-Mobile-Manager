// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:astrbot_mobile_manager/core/api/astrbot_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer dashboard;
  late AstrBotApi api;

  setUp(() async {
    dashboard = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api = AstrBotApi(
      Uri(scheme: 'http', host: '127.0.0.1', port: dashboard.port),
    );
  });

  tearDown(() async {
    api.close();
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
            'Bearer fixture-token',
          );
          final data = switch (request.uri.path) {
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
            expect(
              request.uri.queryParameters['sections'],
              'daily_usage,messages',
            );
          }
          if (request.uri.path == '/api/v1/stats/provider-tokens') {
            expect(request.uri.queryParameters['days'], '1');
          }
          await _reply(request, data, status: data == null ? 503 : 200);
        }
      });

      await expectLater(
        api.signIn(username: 'panel', password: 'test-only'),
        throwsA(_problem(AstrBotApiProblem.verificationRequired)),
      );
      expect(api.signedIn, isFalse);
      await api.signIn(
        username: 'panel',
        password: 'test-only',
        code: '123456',
      );
      final snapshot = await api.fetchOverview();
      expect(snapshot.today.messages, 0);
      expect(snapshot.today.tokens, 920);
      expect(snapshot.today.activeSessions, 3);
      expect(snapshot.yesterday.messages, 14);
      expect(snapshot.startedAt?.millisecondsSinceEpoch, 1780000000000);
      expect(snapshot.messageSeries, [6, 7]);
      expect(snapshot.tokenSeries, [24, 33]);
      expect(snapshot.platforms?.map((item) => item.status), ['运行中', '异常']);
      expect(snapshot.providers, isNull);
      expect(snapshot.plugins?.map((item) => item.status), ['已启用', '已停用']);
      expect(calls, contains('/api/v1/providers'));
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
      api.signIn(username: 'panel', password: 'test-only'),
      throwsA(_problem(AstrBotApiProblem.setupRequired)),
    );
    expect(loginCalls, 0);
    needsSetup = false;
    await api.signIn(username: 'panel', password: 'test-only');
    await expectLater(
      api.fetchOverview(),
      throwsA(_problem(AstrBotApiProblem.unsupported)),
    );
    redirected = true;
    await expectLater(
      api.fetchOverview(),
      throwsA(_problem(AstrBotApiProblem.expired)),
    );
    expect(api.signedIn, isFalse);
    expect(
      () => AstrBotApi(Uri.parse('https://astrbot.example/api')),
      throwsArgumentError,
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
          expect(request.headers.value('accept'), 'text/event-stream');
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
    await api.signIn(username: 'panel', password: 'test-only');
    await api.request(
      '/providers/enabled',
      method: DashboardMethod.patch,
      body: {'provider_id': 'model/vendor?variant', 'enabled': false},
    );
    expect(settingsChanged, isTrue);
    final events = await api.chatStream('/chat', {
      'session_id': 'session-1',
      'message': [
        {'type': 'plain', 'text': '你好'},
      ],
      'enable_streaming': true,
    }).toList();
    expect(events, [
      {'type': 'plain', 'data': '答复'},
      {'type': 'end'},
    ]);
  });
}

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
