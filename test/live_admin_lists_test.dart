// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/overview/overview_repository.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/mobile_ui/connected/dashboard_session.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/live_admin_pagination.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/live_admin_widgets.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/live_core_management_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/settings/live_maintenance_page.dart';
import 'package:astrbot_mobile_manager/services/connection_controller.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _row(String label) => find.widgetWithText(PreviewRow, label);

Future<void> _mount(
  WidgetTester tester,
  Widget page, {
  _TestSession? session,
}) async {
  await tester.pumpWidget(
    PreviewChrome(
      bottomInset: 0,
      theme: PreviewTheme.light,
      glassMode: GlassMode.solid,
      reduceTransparency: false,
      systemReduceTransparency: false,
      highContrast: false,
      child: CupertinoApp(
        home: page,
        builder: session == null
            ? null
            : (_, child) =>
                  DashboardConnectionScope(session: session, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _pull(WidgetTester tester) async {
  final scroll = find.byType(CustomScrollView);
  final gesture = await tester.startGesture(
    tester.getTopLeft(scroll) + const Offset(24, 175),
  );
  await gesture.moveBy(const Offset(0, 300));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.up();
  await tester.pumpAndSettle();
}

class _Overview extends Fake implements OverviewRepository {
  int refreshes = 0;

  @override
  Future<void> refresh({bool force = false}) async {
    expect(force, isTrue);
    refreshes++;
  }
}

class _TestSession extends Fake implements DashboardSession {
  _TestSession(this.sdk);

  final AstrBotSdk sdk;
  @override
  int? refreshLease = 1;
  @override
  final _Overview overviewRepository = _Overview();

  @override
  ConnectionChannel? get verifiedChannel => refreshLease == null
      ? null
      : (
          instanceId: 'fixture',
          address: Uri.parse('http://localhost'),
          generation: refreshLease!,
          certificateFingerprint: null,
        );

  @override
  AstrBotSdk Function() scopedSdk() =>
      () => sdk;
}

class _FixtureSdk extends Fake implements AstrBotSdk {
  final calls = <AstrBotOperation, int>{};
  final detail = Completer<void>();
  bool enabled = true;
  bool writeUnknown = false;
  bool readFailure = false;

  @override
  Future<Object?> json(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) async {
    calls.update(operation, (count) => count + 1, ifAbsent: () => 1);
    switch (operation) {
      case AstrBotOperation.listProviders:
        return {
          'providers': [
            {'id': 'fixture-model', 'model': 'test-model', 'enable': enabled},
            {'id': 'another-model', 'model': 'different'},
          ],
        };
      case AstrBotOperation.getProviderById:
        expect(query['provider_id'], 'fixture-model');
        await detail.future;
        return {
          'provider': {'id': 'fixture-model', 'enable': enabled},
        };
      case AstrBotOperation.setProviderEnabledById:
        enabled = (body as SetProviderEnabledByIdBody).enabled;
        if (writeUnknown) {
          throw const AstrBotApiException(AstrBotApiProblem.resultUnknown);
        }
        return null;
      case AstrBotOperation.listChangelogVersions:
        return {
          'versions': ['4.30.3'],
        };
      case AstrBotOperation.getChangelog:
        expect(path['version'], '4.30.3');
        await detail.future;
        if (readFailure) {
          throw const AstrBotApiException(AstrBotApiProblem.unavailable);
        }
        return {'content': '受控更新日志'};
      default:
        throw StateError('Unexpected operation: ${operation.name}');
    }
  }
}

void main() {
  for (final paged in [false, true]) {
    testWidgets('${paged ? 'Paged' : 'Ordinary'} list opens a delayed detail', (
      tester,
    ) async {
      final read = Completer<void>();
      var loads = 0;
      Future<void> open(BuildContext context) async {
        await read.future;
        if (!context.mounted) return;
        await pushPreviewPage(
          context,
          title: '详情',
          builder: (_) => const PreviewPage(title: '详情', sections: []),
        );
      }

      await _mount(
        tester,
        paged
            ? LiveAdminPagination(
                title: '记录',
                load: (page, query) async {
                  loads++;
                  return {
                    'items': [
                      {'name': '测试记录'},
                    ],
                  };
                },
                name: (row) => row['name'] as String,
                open: (context, row, _) => open(context),
              )
            : LiveAdminCatalog<String>(
                title: '记录',
                load: () async {
                  loads++;
                  return ['测试记录'];
                },
                name: (row) => row,
                open: (context, row, _) => open(context),
              ),
      );
      await tester.tap(_row('测试记录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      read.complete();
      await tester.pumpAndSettle();

      expect(find.text('详情'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_row('测试记录'), findsOneWidget);
      expect(loads, 1);
    });
  }

  for (final changelog in [false, true]) {
    testWidgets('Live ${changelog ? 'changelog' : 'model'} entry and return', (
      tester,
    ) async {
      final sdk = _FixtureSdk();
      final session = _TestSession(sdk);
      final entry = changelog ? 'v4.30.3' : 'fixture-model';
      final list = changelog
          ? AstrBotOperation.listChangelogVersions
          : AstrBotOperation.listProviders;
      await _mount(
        tester,
        PreviewPage(
          title: '管理',
          sections: [
            PreviewSection(
              rows: [
                Builder(
                  builder: (context) => PreviewRow(
                    label: '打开',
                    onTap: () => changelog
                        ? openLiveMaintenance(
                            context,
                            session,
                            MaintenanceArea.changelog,
                          )
                        : openCoreAdministration(
                            context,
                            session,
                            CoreAdmin.providers,
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
        session: session,
      );
      await _tap(tester, _row('打开'));
      await tester.enterText(find.byType(CupertinoSearchTextField), entry);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(_row(entry));
      await tester.pump();
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      sdk.detail.complete();
      await tester.pumpAndSettle();
      if (changelog) {
        expect(find.text('受控更新日志'), findsOneWidget);
      } else {
        expect(_row('模型 ID'), findsOneWidget);
      }
      await _back(tester);
      expect(_row(entry), findsOneWidget);
      expect(find.text(entry), findsWidgets);
      expect(_row('another-model'), findsNothing);
      expect(sdk.calls[list], 1);
      expect(session.overviewRepository.refreshes, 0);

      if (changelog) {
        sdk.readFailure = true;
        await tester.tap(_row(entry));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(CupertinoAlertDialog), findsOneWidget);
        await _tap(tester, find.widgetWithText(CupertinoDialogAction, '好'));
        expect(sdk.calls[list], 1);
        sdk.readFailure = false;
        await _tap(tester, _row(entry));
        expect(find.text('受控更新日志'), findsOneWidget);
      } else {
        await _tap(tester, _row(entry));
        await tester.tap(_row('删除模型'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await _tap(tester, find.widgetWithText(CupertinoDialogAction, '取消'));
        await _back(tester);
        expect(sdk.calls[list], 1);
        expect(session.overviewRepository.refreshes, 0);

        await _tap(tester, _row(entry));
        await _tap(tester, _row('停用模型'));
        expect(_row('启用模型'), findsOneWidget);
        expect(sdk.calls[list], 1);
        await _back(tester);
        expect(sdk.calls[list], 2);
        expect(session.overviewRepository.refreshes, 1);

        await _tap(tester, _row(entry));
        sdk.writeUnknown = true;
        await tester.tap(_row('启用模型'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(CupertinoAlertDialog), findsOneWidget);
        await _tap(tester, find.widgetWithText(CupertinoDialogAction, '好'));
        await _back(tester);
        expect(sdk.calls[list], 3);
        expect(session.overviewRepository.refreshes, 2);
      }
    });
  }

  testWidgets('An empty catalog can refresh, fail, retry and reconnect', (
    tester,
  ) async {
    final session = _TestSession(_FixtureSdk());
    var loads = 0;
    var changes = 0;
    final catalog = LiveAdminCatalog<String>(
      title: '消息平台',
      load: () async => switch (++loads) {
        1 => [],
        2 => throw const AstrBotApiException(AstrBotApiProblem.unavailable),
        _ => ['平台实例'],
      },
      name: (item) => item,
      open: (_, _, _) async {},
      onChanged: () => changes++,
    );

    await _mount(tester, catalog, session: session);
    expect(_row('暂无记录'), findsOneWidget);
    expect(_row('刷新'), findsNothing);
    await _pull(tester);
    expect(loads, 2);
    expect(_row('暂无记录'), findsOneWidget);
    expect(_row('重试'), findsOneWidget);
    await _tap(tester, _row('重试'));
    expect(loads, 3);
    expect(_row('平台实例'), findsOneWidget);

    session.refreshLease = null;
    await _mount(tester, catalog, session: session);
    expect(_row('显示上次读取的数据'), findsOneWidget);
    expect(tester.widget<PreviewRow>(_row('平台实例')).onTap, isNull);
    await _pull(tester);
    expect(loads, 3);
    session.refreshLease = 2;
    await _mount(tester, catalog, session: session);
    expect(loads, 4);
    expect(_row('平台实例'), findsOneWidget);
    expect(changes, 0);
  });

  testWidgets('Paged refresh keeps the selection and retries or clamps it', (
    tester,
  ) async {
    final requests = <(int, String)>[];
    var total = 2;
    var fail = false;
    await _mount(
      tester,
      LiveAdminPagination(
        title: 'Trace',
        load: (page, query) async {
          requests.add((page, query));
          if (fail) {
            throw const AstrBotApiException(AstrBotApiProblem.unavailable);
          }
          return {
            'total': total,
            'page_size': 1,
            'items': [
              if (page <= total) {'label': '记录 $page'},
            ],
          };
        },
        name: (row) => row['label'] as String,
        search: true,
        open: (context, row, changed) => pushPreviewPage(
          context,
          title: '详情',
          builder: (context) => PreviewPage(
            title: '详情',
            sections: [
              PreviewSection(
                rows: [
                  PreviewRow(
                    label: '保存',
                    onTap: () {
                      changed();
                      Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await _tap(tester, _row('搜索'));
    await tester.enterText(find.byType(CupertinoTextField), '过滤');
    await _tap(tester, find.widgetWithText(CupertinoDialogAction, '确定'));
    await _tap(tester, _row('下一页'));
    await _tap(tester, _row('记录 2'));
    await _back(tester);
    expect(requests, [(1, ''), (1, '过滤'), (2, '过滤')]);
    expect(_row('第 2 页'), findsOneWidget);
    expect(find.text('过滤'), findsOneWidget);

    await _tap(tester, _row('记录 2'));
    await _tap(tester, _row('保存'));
    expect(requests.skip(3), [(2, '过滤')]);

    fail = true;
    await _pull(tester);
    expect(requests.last, (2, '过滤'));
    expect(_row('记录 2'), findsOneWidget);
    expect(_row('重试'), findsOneWidget);
    fail = false;
    total = 1;
    await _tap(tester, _row('重试'));
    expect(requests.skip(4), [(2, '过滤'), (2, '过滤'), (1, '过滤')]);
    expect(_row('第 1 页'), findsOneWidget);
    expect(_row('记录 1'), findsOneWidget);

    total = 0;
    await _pull(tester);
    expect(_row('暂无记录'), findsOneWidget);
    await _pull(tester);
    expect(requests.skip(7), [(1, '过滤'), (1, '过滤')]);
  });
}
