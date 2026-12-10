// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/core/api/astrbot_api.dart';
import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/overview/overview_repository.dart';
import 'package:astrbot_mobile_manager/data/management/plugin_workbench.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/dashboard_shell.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/mobile_ui/connected/live_dashboard.dart';
import 'package:astrbot_mobile_manager/models/connection_problem.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:astrbot_mobile_manager/services/connection_controller.dart';
import 'package:astrbot_mobile_manager/services/dashboard_session.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _row(String label) => find.widgetWithText(PreviewRow, label);
Finder _tab(DashboardTab tab) => find.byKey(ValueKey('tab-${tab.label}'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.dragUntilVisible(
      finder.hitTestable(),
      find.byType(CustomScrollView).first,
      const Offset(0, -220),
    );
  }
  await tester.tap(finder.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _mount(
  WidgetTester tester,
  _Session session, {
  VoidCallback? onOpenWebUi,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(402, 874);
  tester.view.viewPadding = const FakeViewPadding(top: 56, bottom: 34);
  tester.view.padding = tester.view.viewPadding;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    LiveDashboard(
      session: session,
      theme: PreviewTheme.dark,
      reduceTransparency: false,
      onThemeSelected: (_) {},
      onReduceTransparencyChanged: (_) {},
      onOpenServer: () {},
      onOpenWebUi: onOpenWebUi ?? () {},
      onOpenPluginView: (_, _) {},
      onOpenConnection: () {},
    ),
  );
  await tester.pumpAndSettle();
}

class _Repository extends ChangeNotifier implements OverviewRepository {
  static final observedAt = DateTime.utc(2026, 12, 7, 4);
  static final sample = OverviewData(
    observedAt: observedAt,
    startedAt: observedAt.subtract(const Duration(hours: 3)),
    hostObservedAt: observedAt,
    processObservedAt: observedAt,
    hostResources: const HostResources(
      uptimeSeconds: 28800,
      cpuPercent: 37,
      memory: (used: 2048, total: 8192),
      disk: (used: 50, total: 100),
    ),
    processResources: const ProcessResources(
      cpuPercent: 8,
      memoryMib: 120,
      threads: 9,
    ),
  );

  int pulls = 0;
  OverviewState _state = OverviewState(online: true, now: observedAt);

  @override
  OverviewState get state => _state;

  void update(OverviewState state) {
    _state = state;
    notifyListeners();
  }

  @override
  Future<void> refresh({bool force = false}) async {
    if (force) pulls++;
  }
}

class _Connection extends Fake implements ConnectionController {
  @override
  ConnectionPhase get phase => ConnectionPhase.connected;

  @override
  ConnectionProblem? problem;
}

class _Session extends Fake implements DashboardSession {
  _Session({this.authenticated = false, this.selectedTab = 0});

  final _changes = ChangeNotifier();

  @override
  final connection = _Connection();
  @override
  final _Repository overviewRepository = _Repository();
  @override
  final pluginWorkbench = PluginWorkbench(
    read: (_) async => null,
    write: (_, _) async {},
  );
  @override
  final profile = const ConnectionProfile(
    name: '测试服务器',
    host: 'fixture.test',
    username: 'ssh-user',
  );
  @override
  bool authenticated;
  @override
  int selectedTab;
  @override
  int accountGeneration = 0;
  @override
  bool get online => overviewRepository.state.online;
  @override
  int? get refreshLease => authenticated && online ? 1 : null;
  @override
  ConnectionChannel? get verifiedChannel => refreshLease == null
      ? null
      : (
          instanceId: 'fixture',
          address: Uri.parse('http://localhost'),
          generation: 1,
          certificateFingerprint: null,
        );
  @override
  bool get restoring => false;
  @override
  bool get cacheCleanupFailed => false;
  @override
  bool get canRetryRestore => false;
  @override
  AstrBotApiProblem? get authProblem => null;
  @override
  String? get username => authenticated ? 'panel' : null;
  @override
  OverviewData? get overview => overviewRepository.state.data;
  @override
  AstrBotSdk Function() scopedSdk() => _OverviewSdk.new;

  @override
  void addListener(VoidCallback listener) => _changes.addListener(listener);
  @override
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);
  @override
  void selectTab(int index) {
    if (authenticated) selectedTab = index;
  }

  void updateOverview(OverviewState state) {
    overviewRepository.update(state);
    _changes.notifyListeners();
  }

  @override
  Future<void> signIn(String name, String password, {String? code}) async {
    expect(name, 'panel');
    expect(password, 'fixture-password');
    authenticated = true;
    selectedTab = DashboardTab.overview.index;
    accountGeneration++;
    updateOverview(
      OverviewState(
        online: true,
        now: _Repository.observedAt,
        data: _Repository.sample,
      ),
    );
  }

  @override
  Future<void> signOutFromSettings() async {
    authenticated = false;
    selectedTab = DashboardTab.overview.index;
    accountGeneration++;
    updateOverview(OverviewState(online: true, now: _Repository.observedAt));
  }
}

class _OverviewSdk extends Fake implements AstrBotSdk {
  @override
  Future<Object?> json(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) async => switch (operation) {
    AstrBotOperation.listConfigProfiles => {'info_list': []},
    _ => throw StateError('Unexpected operation: ${operation.name}'),
  };
}

void main() {
  testWidgets('Live tabs lead to login and sign-out clears account routes', (
    tester,
  ) async {
    final session = _Session();
    var webUiOpens = 0;
    await _mount(tester, session, onOpenWebUi: () => webUiOpens++);
    for (final tab in [DashboardTab.configuration, DashboardTab.extensions]) {
      await _tap(tester, _tab(tab));
      await _tap(tester, _row('登录 AstrBot 面板'));
      expect(find.text('面板用户名'), findsOneWidget);
    }
    await _tap(tester, _tab(DashboardTab.more));
    await _tap(tester, _row('会话与聊天'));
    final fields = find.byType(CupertinoTextField);
    await tester.enterText(fields.at(0), 'panel');
    await tester.enterText(fields.at(1), 'fixture-password');
    await _tap(tester, _row('登录'));
    expect(find.text('AstrBot 正常运行'), findsOneWidget);
    expect(session.selectedTab, DashboardTab.overview.index);

    await _tap(tester, find.byKey(const ValueKey('overview-more')));
    await _tap(tester, _row('打开官方 WebUI'));
    expect(webUiOpens, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, _tab(DashboardTab.more));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    scroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    await _tap(tester, _row('账号'));
    expect(_row('双因素认证'), findsOneWidget);
    expect(_row('开发者 API Key'), findsOneWidget);
    await _tap(tester, _row('退出登录'));
    expect(find.text('面板用户名'), findsOneWidget);
    expect(session.selectedTab, DashboardTab.overview.index);
    await _tap(tester, _tab(DashboardTab.more));
    expect(_row('账号'), findsOneWidget);
    expect(_row('开发者 API Key'), findsNothing);
  });

  testWidgets(
    'Live overview uses repository samples, cache age and pull-refresh',
    (tester) async {
      final session = _Session(
        authenticated: true,
        selectedTab: DashboardTab.configuration.index,
      );
      final observedAt = _Repository.observedAt;
      final sample = _Repository.sample;
      session.updateOverview(
        OverviewState(online: true, now: observedAt, data: sample),
      );
      await _mount(tester, session);
      expect(_row('配置档案'), findsOneWidget);
      expect(_row('系统配置'), findsOneWidget);
      await _tap(tester, _tab(DashboardTab.overview));
      expect(find.text('测试服务器 · 已运行 3 小时 0 分钟'), findsOneWidget);
      expect(find.text('主机 CPU 37.0%'), findsOneWidget);
      expect(find.text('实时 · 更新于 12:00'), findsOneWidget);
      expect(_row('运行日志').hitTestable(), findsOneWidget);
      final pull = await tester.startGesture(const Offset(50, 210));
      await pull.moveBy(const Offset(0, 310));
      await tester.pump(const Duration(milliseconds: 100));
      await pull.up();
      await tester.pumpAndSettle();
      expect(session.overviewRepository.pulls, 1);

      session.updateOverview(
        OverviewState(
          online: true,
          now: observedAt,
          data: sample,
          cached: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('上次同步的数据'), findsOneWidget);
      session.updateOverview(
        OverviewState(
          online: false,
          now: observedAt.add(OverviewState.snapshotMaxAge),
          data: sample,
          cached: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('连接中断'), findsOneWidget);
      session.connection.problem = ConnectionProblem.dashboardApiUnavailable;
      session.updateOverview(session.overviewRepository.state);
      await tester.pumpAndSettle();
      expect(find.text('面板 API 暂不可用'), findsOneWidget);
      expect(find.textContaining('缓存 · 已过期'), findsOneWidget);
      await _tap(tester, _row('资源监控'));
      expect(find.text('8.0%'), findsOneWidget);
      expect(find.text('120 MiB'), findsOneWidget);
      expect(_row('Python 活跃线程'), findsOneWidget);
    },
  );
}
