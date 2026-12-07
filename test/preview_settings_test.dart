// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/main_preview.dart' as preview;
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_account.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_settings.dart';
import 'package:astrbot_mobile_manager/mobile_ui/settings/settings_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _row(String text) => find.widgetWithText(PreviewRow, text);
Finder _field(String id) => find.byKey(ValueKey('settings-field-$id'));
Finder _alert(String text) => find.descendant(
  of: find.byType(CupertinoAlertDialog),
  matching: find.text(text),
);
Finder _choice(String text) => find.descendant(
  of: find.byType(CupertinoActionSheet),
  matching: find.text(text),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.dragUntilVisible(
      finder.hitTestable(),
      find.byType(CustomScrollView).first,
      const Offset(0, -220),
      maxIteration: 15,
    );
  }
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

Future<DemoSettingsStore> _launch(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(420, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  preview.main();
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('tab-更多')));
  return tester
      .widget<PreviewSettingsPage>(find.byType(PreviewSettingsPage))
      .demo
      .settings;
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Server timeouts can retry and a rejected fingerprint stays disconnected',
    (tester) async {
      await _launch(tester);
      await _tap(tester, _row('服务器连接'));
      await _tap(tester, _row('编辑连接配置'));
      await tester.enterText(_field('port'), '0');
      await _tap(tester, find.text('保存'));
      expect(find.text('SSH 端口应为 1 至 65535'), findsOneWidget);
      await tester.enterText(_field('port'), '2222');
      await _tap(tester, find.text('保存'));
      await _tap(tester, _row('测试并连接'));
      await _tap(tester, _choice('模拟连接超时'));
      await tester.pump(DemoSettingsStore.connectionDelay);
      expect(find.text('连接测试超时'), findsOneWidget);
      await _tap(tester, _row('重试连接'));
      await tester.pump(DemoSettingsStore.connectionDelay);
      await _tap(tester, _row('拒绝指纹'));
      expect(find.text('已拒绝主机指纹'), findsOneWidget);
      await _tap(tester, _row('重试连接'));
      await tester.pump(DemoSettingsStore.connectionDelay);
      await _tap(tester, _row('信任并连接'));
      expect(find.text('已连接'), findsOneWidget);
      await _tap(tester, _row('清除样例配置'));
      await _tap(tester, _alert('取消'));
      expect(find.text('已连接'), findsOneWidget);
    },
  );

  testWidgets(
    'Backup restore can be canceled and its detail and alert follow system appearance',
    (tester) async {
      final dispatcher = tester.platformDispatcher;
      dispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      final store = await _launch(tester);
      await _tap(tester, _row('系统运行信息'));
      await _tap(tester, _row('编辑系统配置'));
      await tester.enterText(_field('label'), '备份前配置');
      await _tap(tester, find.text('保存'));
      expect(find.text('备份前配置'), findsOneWidget);
      await _back(tester);
      await _tap(tester, _row('备份'));
      await _tap(tester, _row('创建备份'));
      await tester.enterText(_field('backup'), '验收备份');
      await _tap(tester, find.text('创建'));
      await tester.pump(DemoSettingsStore.stepInterval);
      expect(find.textContaining('进行中'), findsOneWidget);
      await tester.pump(DemoSettingsStore.stepInterval * 4);
      await _tap(tester, _row('验收备份'));
      store.saveSystem(DemoSettingsStore.defaultSystem);
      await tester.pump();
      await _tap(tester, _row('校验与恢复'));
      expect(find.text('校验通过'), findsOneWidget);
      await _tap(tester, _row('恢复此备份'));
      final alert = find.byType(CupertinoAlertDialog);
      expect(
        CupertinoTheme.brightnessOf(tester.element(alert)),
        Brightness.light,
      );
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(
        CupertinoTheme.brightnessOf(tester.element(alert)),
        Brightness.dark,
      );
      expect(
        CupertinoTheme.brightnessOf(tester.element(_row('校验结果'))),
        Brightness.dark,
      );
      await _tap(tester, _alert('取消'));
      expect(find.text('验收备份'), findsWidgets);
      expect(store.system.label, DemoSettingsStore.defaultSystem.label);
      expect(store.task(DemoMaintenanceKind.restore), isNull);
      await _tap(tester, _row('恢复此备份'));
      await _tap(tester, _alert('恢复'));
      await tester.pump(DemoSettingsStore.stepInterval * 4);
      expect(store.system.label, '备份前配置');
    },
  );

  testWidgets(
    'Updates fail visibly, retry the same release and use a recovery token',
    (tester) async {
      final store = await _launch(tester);
      await _tap(tester, _row('更新'));
      await _tap(tester, _row('模拟核心更新'));
      await _tap(tester, _choice('4.23.1'));
      await _tap(tester, _alert('开始更新'));
      await tester.pump(DemoSettingsStore.stepInterval * 2);
      expect(find.textContaining('更新失败'), findsOneWidget);
      expect(store.coreVersion, '4.22.0');
      await _tap(tester, _row('重试更新'));
      await tester.pump(DemoSettingsStore.stepInterval * 4);
      expect(store.coreVersion, '4.23.1');
      await _back(tester);
      await _tap(tester, _row('重启与升级恢复'));
      await _tap(tester, _row('重启样例服务'));
      await _tap(tester, _alert('取消'));
      expect(store.connected, isTrue);
      await _tap(tester, _row('使用恢复令牌'));
      await tester.enterText(_field('token'), 'WRONG');
      await _tap(tester, find.text('恢复'));
      expect(find.text('样例恢复令牌错误'), findsOneWidget);
      await tester.enterText(_field('token'), DemoSettingsStore.recoveryToken);
      await _tap(tester, find.text('恢复'));
      expect(store.connected, isFalse);
      await tester.pump(DemoSettingsStore.stepInterval * 4);
      expect(store.connected, isTrue);
      expect(store.recoveryPending, isFalse);
    },
  );

  testWidgets(
    'An interrupted upload can retry and a damaged archive cannot restore',
    (tester) async {
      final store = await _launch(tester);
      await _tap(tester, _row('备份'));
      await _tap(tester, _row('上传样例备份'));
      await _tap(tester, _choice('损坏样例档案'));
      await _tap(tester, _row('取消上传'));
      expect(store.backups, hasLength(1));
      await _tap(tester, _row('重试上传'));
      await tester.pump(DemoSettingsStore.stepInterval * 4);
      await _tap(tester, _row(DemoSettingsStore.damagedBackup));
      await _tap(tester, _row('校验与恢复'));
      expect(find.text('校验失败'), findsOneWidget);
      expect(_row('恢复此备份'), findsNothing);
      expect(store.task(DemoMaintenanceKind.restore), isNull);
    },
  );

  testWidgets(
    'First setup leads to login, TOTP recovery and API key revocation',
    (tester) async {
      final store = await _launch(tester);
      await _tap(tester, _row('账号'));
      await _tap(tester, _row('初始化样例账号'));
      await tester.enterText(_field('password'), DemoAccount.samplePassword);
      await _tap(tester, find.text('初始化'));
      expect(find.text('首启公告'), findsOneWidget);
      await _tap(tester, _alert('好'));
      await _tap(tester, _row('登录'));
      await tester.enterText(_field('password'), 'wrong');
      await _tap(tester, find.text('登录'));
      expect(find.text('账号或密码错误，请重试'), findsOneWidget);
      await tester.enterText(_field('password'), DemoAccount.samplePassword);
      await _tap(tester, find.text('登录'));
      await _tap(tester, _row('双重验证'));
      await _tap(tester, _row('验证并启用'));
      await tester.enterText(_field('code'), '654321');
      await _tap(tester, find.text('启用'));
      expect(find.text('验证码错误，请重试'), findsOneWidget);
      await tester.enterText(_field('code'), DemoAccount.verificationCode);
      await _tap(tester, find.text('启用'));
      final code = store.account.recoveryCodes.first;
      expect(find.text(code), findsOneWidget);
      await _back(tester);
      await _back(tester);
      await _tap(tester, _row('退出登录'));
      await _tap(tester, _alert('退出'));
      await _tap(tester, _row('登录'));
      await tester.enterText(_field('password'), DemoAccount.samplePassword);
      await _tap(tester, find.text('登录'));
      await _tap(tester, find.text('取消'));
      await _tap(tester, _row('使用恢复码'));
      await tester.enterText(_field('recovery'), code);
      await _tap(tester, find.text('验证'));
      expect(store.account.recoveryCodes, isNot(contains(code)));
      await _tap(tester, _row('API 密钥'));
      await _tap(tester, _row('签发样例密钥'));
      final field = find.descendant(
        of: find.byType(CupertinoAlertDialog),
        matching: find.byType(CupertinoTextField),
      );
      await tester.enterText(field, '演示集成');
      await tester.pump();
      await _tap(tester, _alert('保存'));
      await _tap(tester, _row('吊销密钥'));
      await _tap(tester, _alert('吊销'));
      expect(find.text('已失效'), findsOneWidget);
      await _tap(tester, _row('删除密钥'));
      await _tap(tester, _alert('取消'));
      expect(store.account.keys.single.revoked, isTrue);
    },
  );
}
