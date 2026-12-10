// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/app.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:astrbot_mobile_manager/screens/connection/connection_screen.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

void main() {
  testWidgets('First launch displays the connection form and settings', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(450, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AstrBotMobileApp(store: testStore()));
    await tester.pumpAndSettle();
    expect(find.text('连接服务器'), findsOneWidget);
    final formContext = tester.element(find.byType(ConnectionScreen));
    expect(
      DefaultTextStyle.of(formContext).style,
      CupertinoTheme.of(formContext).textTheme.textStyle,
    );
    expect(find.text('127.0.0.1'), findsNothing);
    await tester.tap(find.text('高级设置'));
    await tester.pumpAndSettle();
    expect(find.text('127.0.0.1'), findsOneWidget);
    expect(find.text('6185'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('server-settings')));
    await tester.pumpAndSettle();
    expect(find.text('跟随系统'), findsOneWidget);
    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.textContaining('非官方社区客户端'), findsOneWidget);
    expect(find.text('AstrBot 项目声明'), findsOneWidget);
  });

  testWidgets('Connection form validates fields and submits one profile', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ConnectionProfile? savedProfile;
    SshCredentials? savedCredentials;
    await tester.pumpWidget(
      CupertinoApp(
        home: PreviewChrome(
          bottomInset: 0,
          theme: PreviewTheme.system,
          glassMode: GlassMode.automatic,
          reduceTransparency: false,
          systemReduceTransparency: false,
          highContrast: false,
          child: ConnectionScreen(
            onSave: (profile, credentials) async {
              savedProfile = profile;
              savedCredentials = credentials;
            },
          ),
        ),
      ),
    );
    Finder field(String label) => find.byKey(ValueKey(label));
    await tester.enterText(field('SSH 主机'), 'https://example.org');
    final submit = find.text('保存并连接');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(savedProfile, isNull);
    expect(find.text('请输入 IPv4、IPv6 或主机名'), findsOneWidget);
    await tester.enterText(field('SSH 主机'), 'example.org');
    await tester.enterText(field('SSH 用户名'), 'alice');
    await tester.enterText(field('SSH 密码'), 'test-only-password');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(savedProfile?.dashboardHost, '127.0.0.1');
    expect(savedProfile?.dashboardPort, 6185);
    expect(savedProfile?.username, 'alice');
    expect(savedCredentials?.secret, 'test-only-password');
  });
}
