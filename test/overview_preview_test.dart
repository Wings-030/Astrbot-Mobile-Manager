// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/main_preview.dart' as preview;
import 'package:astrbot_mobile_manager/mobile_ui/components/activity_chart.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_data.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_store.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/service_category.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/service_list_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _messages = ValueKey('activity-messages');
const _tokens = ValueKey('activity-tokens');
const _total = ValueKey('activity-total');
const _selection = ValueKey('activity-selection');

Future<void> _launch(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  preview.main();
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    if (finder.evaluate().isEmpty) {
      await tester.dragUntilVisible(
        finder.hitTestable(),
        find.byType(CustomScrollView).first,
        const Offset(0, -200),
      );
    } else {
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    }
    await tester.pumpAndSettle();
  }
  await tester.tap(finder.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Finder _row(String label) => find.widgetWithText(PreviewRow, label);
Finder _tab(String label) => find.byKey(ValueKey('tab-$label'));

String? _text(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data;

void main() {
  test(
    'Activity uses the observed Hong Kong day and merges events into hours',
    () {
      final store = DemoStore();
      addTearDown(store.dispose);
      final today = store.snapshot.activityBuckets(DemoActivityRange.day);
      final week = store.snapshot.activityBuckets(DemoActivityRange.week);

      expect(today.map((bucket) => bucket.at.add(demoTimeZone).hour), [
        7,
        8,
        9,
        10,
        11,
        12,
      ]);
      expect(week, hasLength(7));
      expect(week.last.messages, 1284);
      expect(week.last.tokens, 82600);

      store.advance(const Duration(minutes: 2));
      final cached = store.snapshot.activityBuckets(DemoActivityRange.day);
      expect(cached, hasLength(6));
      expect(cached.last.tokens, 13980);
      expect(store.snapshot.connected, isFalse);

      final unknown = DemoSnapshot(
        scenario: DemoScenario.disconnected,
        connected: false,
        now: demoStart,
        lastUpdated: null,
        startedAt: demoStart,
        activity: today,
        platforms: const [],
        providers: const [],
        plugins: const [],
        sessions: const [],
      );
      expect(unknown.activityBuckets(DemoActivityRange.day), isEmpty);
      expect(ServiceCategory.platforms.summary(unknown), '暂无数据');
    },
  );

  testWidgets(
    'Overview cards open day and week trends with precise selectable values',
    (tester) async {
      await _launch(tester, const Size(390, 800));

      expect(find.text('1,284'), findsOneWidget);
      expect(find.text('82.6K'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Token 消耗，82,600 Token，查看趋势'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byKey(_messages)).dy,
        tester.getTopLeft(find.byKey(_tokens)).dy,
      );
      await _tap(tester, find.byKey(_tokens));
      expect(_text(tester, _total), '82,600 Token');
      expect(_text(tester, _selection), '12:00 · 13,800 Token');
      final chart = find.byKey(const ValueKey('trend-chart'));
      expect(
        tester.widget<ActivityChart>(chart).style,
        ActivityChartStyle.bars,
      );
      await tester.tapAt(tester.getTopLeft(chart) + const Offset(5, 30));
      await tester.pumpAndSettle();
      expect(_text(tester, _selection), '07:00 · 7,100 Token');

      await _tap(tester, find.text('周'));
      expect(_text(tester, _total), '541,100 Token');
      expect(_text(tester, _selection), '12 月 3 日 · 82,600 Token');
      await _tap(tester, _row('11 月 27 日'));
      expect(_text(tester, _selection), '11 月 27 日 · 65,200 Token');

      await _back(tester);
      await _tap(tester, find.byKey(_messages));
      expect(_text(tester, _total), '1,284 条');
      expect(
        tester.widget<ActivityChart>(chart).style,
        ActivityChartStyle.line,
      );
    },
  );

  testWidgets(
    'Overview opens shared service pages without changing the configuration stack',
    (tester) async {
      await _launch(tester, const Size(390, 560));
      await _tap(tester, _tab('配置'));
      await _tap(tester, _row('模型提供商'));
      expect(find.text('视觉模型'), findsOneWidget);

      await _tap(tester, _tab('概览'));
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pumpAndSettle();
      final priorOffset = scroll.pixels;
      expect(priorOffset, greaterThan(0));
      await _tap(tester, _row('消息平台'));
      expect(find.text('Telegram'), findsOneWidget);
      expect(
        tester.widget<ServiceListPage>(find.byType(ServiceListPage)).category,
        ServiceCategory.platforms,
      );

      await _tap(tester, _tab('配置'));
      expect(find.text('视觉模型'), findsOneWidget);
      await _tap(tester, _tab('概览'));
      expect(find.text('Telegram'), findsOneWidget);
      await _back(tester);
      expect(scroll.pixels, priorOffset);

      await _tap(tester, _row('已启用插件'));
      expect(find.text('天气查询'), findsOneWidget);
      await _back(tester);
      await _tap(tester, _row('模型提供商'));
      expect(find.text('视觉模型'), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.byKey(const ValueKey('overview-more')));
      expect(find.text('服务器与账号'), findsOneWidget);
    },
  );

  testWidgets(
    'Narrow dark overview stacks cards and distinguishes offline states',
    (tester) async {
      final dispatcher = tester.platformDispatcher;
      dispatcher.textScaleFactorTestValue = 2;
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      await _launch(tester, const Size(320, 800));
      final messages = find.byKey(_messages);
      final tokens = find.byKey(_tokens);
      await tester.scrollUntilVisible(messages, 200);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(messages).dy,
        lessThan(tester.getTopLeft(tokens).dy),
      );
      expect(
        CupertinoTheme.brightnessOf(tester.element(messages)),
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byKey(const ValueKey('overview-more')));
      await _tap(tester, _row('无数据'));
      await _tap(tester, _tab('概览'));
      expect(find.text('暂无数据'), findsWidgets);
      await _tap(tester, messages);
      expect(find.text('暂无活动数据'), findsOneWidget);
      await _back(tester);

      await _tap(tester, _tab('更多'));
      await _tap(tester, _row('部分服务异常'));
      await _tap(tester, _tab('概览'));
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('部分服务异常'), findsOneWidget);
      await _tap(tester, _tab('更多'));
      await _tap(tester, _row('连接中断'));
      await _tap(tester, _tab('概览'));
      expect(find.text('连接中断'), findsOneWidget);
      expect(find.text('香港服务器 · 最后更新 12:00'), findsOneWidget);
      await tester.scrollUntilVisible(tokens, 200);
      await tester.pumpAndSettle();
      expect(find.text('82.6K'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
