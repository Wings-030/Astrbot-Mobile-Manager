// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/main_preview.dart' as preview;
import 'package:astrbot_mobile_manager/mobile_ui/components/glass_surface.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _bar = ValueKey('floating-tab-bar');
const _transparency = 'app.astrbotmobile/preview_transparency';

Future<void> _launch(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 720);
  tester.view.viewPadding = const FakeViewPadding(top: 26, bottom: 24);
  tester.view.padding = tester.view.viewPadding;
  addTearDown(tester.view.reset);
  preview.main();
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(ValueKey('tab-$label')));
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String label) async {
  final row = find.widgetWithText(PreviewRow, label);
  if (row.hitTestable().evaluate().isEmpty) {
    final scroll = find.byType(CustomScrollView).first;
    if (row.evaluate().isEmpty) {
      await tester.dragUntilVisible(
        row.hitTestable(),
        scroll,
        const Offset(0, -220),
      );
    } else {
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    }
    await tester.pumpAndSettle();
  }
  await tester.tap(row.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _openConversations(WidgetTester tester) async {
  await _tab(tester, '更多');
  await _open(tester, '会话与聊天');
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

BackdropFilter _filter(WidgetTester tester) => tester.widget<BackdropFilter>(
  find.descendant(of: find.byKey(_bar), matching: find.byType(BackdropFilter)),
);

void main() {
  test('Glass takes the supported path and honors accessibility overrides', () {
    GlassTreatment effective({
      GlassMode mode = GlassMode.automatic,
      bool opaque = false,
      bool reduceMotion = false,
      bool supported = true,
    }) => GlassTreatment.resolve(
      opaque: opaque,
      mode: mode,
      reduceMotion: reduceMotion,
      shaderSupported: supported,
    );

    expect(effective(), GlassTreatment.refractive);
    expect(effective(supported: false), GlassTreatment.frosted);
    expect(effective(reduceMotion: true), GlassTreatment.frosted);
    expect(effective(mode: GlassMode.frosted), GlassTreatment.frosted);
    expect(effective(mode: GlassMode.solid), GlassTreatment.solid);
    expect(effective(opaque: true), GlassTreatment.solid);
  });

  testWidgets('Tab stacks, draft and scroll position survive tab changes', (
    tester,
  ) async {
    await _launch(tester);
    final tabButtons = find.descendant(
      of: find.byKey(_bar),
      matching: find.byType(CupertinoButton),
    );
    expect(
      tester
          .widgetList<CupertinoButton>(tabButtons)
          .map((button) => button.key),
      ['概览', '配置', '扩展', '更多'].map((label) => ValueKey('tab-$label')),
    );
    await _openConversations(tester);
    await _open(tester, '每周资讯整理');
    final input = find.byKey(const ValueKey('chat-draft'));
    await tester.enterText(input, '周末草稿');

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.view.padding = const FakeViewPadding(top: 26);
    await tester.pumpAndSettle();
    expect(find.byKey(_bar), findsNothing);
    expect(input.hitTestable(), findsOneWidget);
    tester.view.resetViewInsets();
    tester.view.padding = tester.view.viewPadding;
    await tester.pumpAndSettle();

    await _tab(tester, '扩展');
    await _open(tester, '已安装插件');
    final last = find.widgetWithText(PreviewRow, '待办清单');
    await tester.dragUntilVisible(
      last.hitTestable(),
      find.byType(CustomScrollView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(last).dy,
      lessThan(tester.getTopLeft(find.byKey(_bar)).dy),
    );
    final lastTop = tester.getTopLeft(last);

    await _tab(tester, '配置');
    await _open(tester, '配置档案');
    expect(find.text('新建配置'), findsOneWidget);
    await _tab(tester, '更多');
    expect(tester.widget<CupertinoTextField>(input).controller!.text, '周末草稿');
    await _tab(tester, '扩展');
    expect(tester.getTopLeft(last), lastTop);
    await _tab(tester, '配置');
    expect(find.text('新建配置'), findsOneWidget);

    await _systemBack(tester);
    expect(find.text('接入与智能体'), findsOneWidget);
    await _tab(tester, '概览');
    await tester.tap(find.byKey(const ValueKey('overview-more')));
    await tester.pumpAndSettle();
    expect(input, findsOneWidget);
    await _tab(tester, '更多');
    expect(input, findsNothing);
    expect(find.text('会话与聊天'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('AstrBot 正常运行'), findsOneWidget);
  });

  testWidgets('Sheet dismisses on system back and solid glass keeps geometry', (
    tester,
  ) async {
    await _launch(tester);
    await _tab(tester, '更多');
    await _open(tester, '外观');
    expect(find.text('取消'), findsOneWidget);
    await _systemBack(tester);
    expect(find.text('取消'), findsNothing);
    expect(find.text('应用设置'), findsOneWidget);
    await _open(tester, '外观');
    await _open(tester, '深色');
    expect(
      CupertinoTheme.brightnessOf(tester.element(find.byKey(_bar))),
      Brightness.dark,
    );

    await _open(tester, '材质对照');
    final bar = find.byKey(_bar);
    expect(_filter(tester).enabled, isTrue);
    final original = tester.getRect(bar);
    await tester.tap(find.text('磨砂'));
    await tester.pumpAndSettle();
    expect(_filter(tester).enabled, isTrue);
    await tester.tap(find.text('实色'));
    await tester.pumpAndSettle();
    expect(_filter(tester).enabled, isFalse);
    expect(tester.getRect(bar), original);
    await tester.tap(find.text('自动'));
    await tester.pumpAndSettle();
    await _systemBack(tester);

    await tester.tap(find.byKey(const ValueKey('reduce-transparency')));
    await tester.pumpAndSettle();
    expect(_filter(tester).enabled, isFalse);
    expect(tester.getRect(bar), original);
    await _tab(tester, '概览');
    expect(find.text('AstrBot 正常运行'), findsOneWidget);
  });

  testWidgets(
    'Landscape chat with large text and keyboard keeps send reachable',
    (tester) async {
      await _launch(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(800, 320);
      tester.view.viewPadding = const FakeViewPadding(top: 24, right: 24);
      tester.view.padding = tester.view.viewPadding;
      await tester.pumpAndSettle();
      await _openConversations(tester);
      final session = find.widgetWithText(PreviewRow, '每周资讯整理');
      await tester.dragUntilVisible(
        session.hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -120),
      );
      await _open(tester, '每周资讯整理');
      final input = find.byKey(const ValueKey('chat-draft'));
      await tester.enterText(input, '第一行\n第二行\n第三行\n第四行');
      tester.view.viewInsets = const FakeViewPadding(bottom: 176);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(input.hitTestable(), findsOneWidget);
      expect(
        find.byKey(const ValueKey('chat-send')).hitTestable(),
        findsOneWidget,
      );
      expect(find.byKey(_bar), findsNothing);
    },
  );

  testWidgets(
    'Cupertino edge swipe pops the active detail and system transparency updates',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel(_transparency);
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await _launch(tester);
      await _openConversations(tester);
      await _open(tester, '每周资讯整理');
      expect(find.byKey(const ValueKey('chat-draft')), findsOneWidget);
      await tester.dragFrom(const Offset(1, 300), const Offset(340, 0));
      await tester.pumpAndSettle();
      expect(find.text('最近会话'), findsOneWidget);

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _transparency,
        const StandardMethodCodec().encodeSuccessEnvelope(true),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(_filter(tester).enabled, isFalse);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _transparency,
        const StandardMethodCodec().encodeSuccessEnvelope(false),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(_filter(tester).enabled, isTrue);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      await _open(tester, '每周资讯整理');
      final input = tester.element(find.byKey(const ValueKey('chat-draft')));
      expect(
        ModalRoute.of(input)!.transitionDuration,
        PreviewStyle.reducedTransitionDuration,
      );
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
