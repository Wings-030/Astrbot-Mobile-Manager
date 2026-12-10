// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/local/dashboard_database.dart';
import 'package:astrbot_mobile_manager/data/management/live_plugin_management_repository.dart';
import 'package:astrbot_mobile_manager/data/management/plugin_workbench.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/preview_app.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

const _first = PluginPage((plugin: 'one', name: 'main'), '仪表盘', '样例');
const _second = PluginPage((plugin: 'one', name: 'detail'), '仪表盘', '样例');
const _third = PluginPage((plugin: 'two', name: 'main'), '仪表盘', '样例');

PluginCatalog _catalog(
  List<PluginPage> pages, {
  Map<String, Object> failures = const {},
}) => (
  installed: {...pages.map((page) => page.id.plugin), ...failures.keys},
  pages: {for (final page in pages) page.id: page},
  failures: failures,
);

Future<void> _flush() => Future<void>.delayed(Duration.zero);

class _PluginsSdk extends Fake implements AstrBotSdk {
  final requests = <String>[];
  final release = Completer<void>();
  var inFlight = 0;
  var peak = 0;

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
    if (operation == AstrBotOperation.listPlugins) {
      expect(query['include_reserved'], isFalse);
      return [
        for (final id in ['one', 'two', 'empty', 'error', 'later', 'last'])
          {
            'name': id,
            'root_dir_name': id,
            'activated': true,
            'failed': false,
            'display_name': '同名插件',
          },
      ];
    }
    expect(operation, AstrBotOperation.listPluginViewsById);
    final pluginId = query['plugin_id'] as String;
    requests.add(pluginId);
    inFlight++;
    if (inFlight > peak) peak = inFlight;
    try {
      await release.future;
      if (pluginId == 'error') {
        throw const AstrBotApiException(AstrBotApiProblem.unsupported);
      }
      return {
        'components': [
          if (pluginId == 'one' || pluginId == 'two')
            {'type': 'page', 'page_name': 'main', 'title': '同名页面'},
          if (pluginId == 'one')
            {'type': 'page', 'page_name': 'detail', 'title': '同名页面'},
          {'type': 'card', 'page_name': 'hidden'},
        ],
      };
    } finally {
      inFlight--;
    }
  }
}

Finder _row(String label) => find.widgetWithText(PreviewRow, label);
Finder _page(PluginPageId id) => find.byKey(ValueKey(id));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Discovery limits requests and preserves same-name page identities',
    () async {
      final sdk = _PluginsSdk();
      final repo = LivePluginManagementRepository(() => sdk);
      final refreshing = repo.discoverPages(() => true);
      await _flush();
      expect(sdk.requests, ['one', 'two', 'empty', 'error']);
      sdk.release.complete();
      final result = (await refreshing)!;
      expect(sdk.peak, 4);
      expect(sdk.requests, hasLength(6));
      expect(result.pages.keys.toSet(), {_first.id, _second.id, _third.id});
      expect(result.pages.values.map((page) => page.title).toSet(), {'同名页面'});
      expect(result.failures.keys, ['error']);
      expect(result.installed, contains('empty'));
    },
  );

  test(
    'Abandoned discovery does not start the remaining page requests',
    () async {
      final sdk = _PluginsSdk();
      final repo = LivePluginManagementRepository(() => sdk);
      var current = true;
      final refreshing = repo.discoverPages(() => current);
      await _flush();
      current = false;
      sdk.release.complete();
      expect(await refreshing, isNull);
      expect(sdk.requests, hasLength(4));
    },
  );

  test(
    'Persist favorites and modules independently by server and account',
    () async {
      final store = testStore();
      final owner = accountScope('alpha', 'owner', 'fingerprint');
      final guest = accountScope('alpha', 'guest', 'fingerprint');
      final other = accountScope('beta', 'owner', 'fingerprint');

      PluginWorkbench open(AccountScope scope) => PluginWorkbench(
        read: (scope) =>
            store.readDashboardHome(scope.instanceId, scope.accountId),
        write: (scope, value) =>
            store.writeDashboardHome(scope.instanceId, scope.accountId, value),
      )..bind(scope, null, (_) async => _catalog([]));

      final workbench = open(owner);
      await _flush();
      await workbench.toggleFavorite(_first);
      await workbench.toggleFavorite(_second);
      await workbench.toggleFavorite(_third);
      await workbench.togglePinned(_third.id);
      await workbench.moveFavorite(_second.id, -1);
      await workbench.saveModules([
        (module: OverviewModule.metrics, visible: false),
        (module: OverviewModule.plugins, visible: true),
      ]);
      workbench.dispose();

      final restored = open(owner);
      final guestWorkbench = open(guest);
      final otherWorkbench = open(other);
      addTearDown(restored.dispose);
      addTearDown(guestWorkbench.dispose);
      addTearDown(otherWorkbench.dispose);
      await _flush();
      expect(restored.favorites.map((entry) => entry.page.id), [
        _third.id,
        _second.id,
        _first.id,
      ]);
      expect(restored.favorites.first.pinned, isTrue);
      expect(restored.modules.first, (
        module: OverviewModule.metrics,
        visible: false,
      ));
      expect(restored.modules[1].module, OverviewModule.plugins);
      expect(restored.modules, hasLength(OverviewModule.values.length));
      for (final isolated in [guestWorkbench, otherWorkbench]) {
        expect(isolated.favorites, isEmpty);
        expect(
          isolated.modules.map((entry) => entry.module),
          OverviewModule.values,
        );
      }
      await restored.toggleFavorite(_second);
      final reopened = open(owner);
      addTearDown(reopened.dispose);
      await _flush();
      expect(reopened.favorites.map((entry) => entry.page.id), [
        _third.id,
        _first.id,
      ]);
    },
  );

  test('Favorite survives failure, disconnect and reinstall', () async {
    final scope = accountScope('server', 'owner', 'fingerprint');
    var catalog = _catalog([_first, _second]);
    Future<PluginCatalog> discover(bool Function() _) async => catalog;
    final workbench = PluginWorkbench(
      read: (_) async => null,
      write: (_, _) async {},
    );
    addTearDown(workbench.dispose);
    workbench.bind(scope, 1, discover);
    await workbench.browse();
    await workbench.toggleFavorite(_first);
    expect(workbench.availability(_first.id), PluginPageAvailability.available);

    catalog = _catalog([], failures: {'one': StateError('fixture')});
    await workbench.browse();
    expect(workbench.availability(_first.id), PluginPageAvailability.failed);
    expect(workbench.isMissing(_first.id), isFalse);
    expect(workbench.pages, hasLength(2));

    workbench.bind(scope, null, discover);
    expect(workbench.availability(_first.id), PluginPageAvailability.offline);
    expect(workbench.favorites.single.page.id, _first.id);
    catalog = _catalog([]);
    workbench.bind(scope, 2, discover);
    await _flush();
    expect(workbench.availability(_first.id), PluginPageAvailability.missing);
    expect(workbench.isMissing(_first.id), isTrue);

    catalog = _catalog([_first]);
    workbench.invalidate();
    await _flush();
    expect(workbench.availability(_first.id), PluginPageAvailability.available);
    expect(workbench.favorites.single.page.id, _first.id);
  });

  test(
    'An old account load cannot overwrite a newly selected account',
    () async {
      final old = accountScope('server', 'old', 'fingerprint');
      final next = accountScope('server', 'next', 'fingerprint');
      final oldRead = Completer<String?>();
      final oldCatalog = Completer<PluginCatalog>();
      final workbench = PluginWorkbench(
        read: (scope) => scope == old
            ? oldRead.future
            : Future.value(
                DashboardHomePreferences(
                  favorites: [(page: _third, pinned: false)],
                ).encode(),
              ),
        write: (_, _) async {},
      );
      addTearDown(workbench.dispose);
      workbench.bind(old, 1, (_) => oldCatalog.future);
      final abandoned = workbench.browse();
      workbench.bind(next, 1, (_) async => _catalog([_third]));
      await _flush();
      expect(workbench.favorites.single.page.id, _third.id);
      oldRead.complete(
        DashboardHomePreferences(favorites: [(page: _first, pinned: true)])
            .encode(),
      );
      oldCatalog.complete(_catalog([_first]));
      await abandoned;
      await _flush();
      expect(workbench.favorites.single.page.id, _third.id);
      expect(workbench.pages.single.id, _third.id);
      expect(
        workbench.availability(_third.id),
        PluginPageAvailability.available,
      );
    },
  );

  testWidgets(
    'Demo workbench search, favorites and overview editing share state',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MobilePreviewApp());
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const ValueKey('tab-扩展')));
      await _tap(tester, _row('插件页面'));
      final search = find.byType(CupertinoSearchTextField);
      await tester.enterText(search, '待办清单');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final checklist = _page((plugin: '待办清单', name: 'checklist'));
      final guide = _page((plugin: '待办清单', name: 'guide'));
      expect(checklist, findsOneWidget);
      expect(guide, findsOneWidget);
      await _tap(
        tester,
        find.descendant(of: checklist, matching: find.byType(CupertinoButton)),
      );
      await _tap(tester, find.text('添加收藏'));
      await _tap(
        tester,
        find.descendant(of: checklist, matching: find.byType(CupertinoButton)),
      );
      await _tap(tester, find.text('置顶'));
      await _back(tester);
      await _tap(tester, find.byKey(const ValueKey('tab-概览')));
      expect(find.text('常用插件'), findsOneWidget);
      expect(checklist, findsOneWidget);
      await _tap(tester, checklist);
      expect(_row('添加样例条目'), findsOneWidget);
      await _back(tester);

      await _tap(tester, find.text('编辑'));
      expect(find.widgetWithText(PreviewRow, '固定显示'), findsOneWidget);
      await _tap(tester, _row('常用插件'));
      await _tap(tester, find.text('上移'));
      expect(
        tester.getTopLeft(_row('常用插件')).dy,
        lessThan(tester.getTopLeft(_row('运行日志')).dy),
      );
      await _tap(tester, _row('常用插件'));
      await _tap(tester, find.text('隐藏模块'));
      await _back(tester);
      expect(checklist, findsNothing);
      await _tap(tester, find.text('编辑'));
      await _tap(tester, _row('恢复默认布局'));
      await _back(tester);
      expect(checklist, findsOneWidget);
    },
  );
}
