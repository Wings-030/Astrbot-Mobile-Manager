// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/conversations/chat_models.dart';
import 'package:astrbot_mobile_manager/data/conversations/chat_records_repository.dart';
import 'package:astrbot_mobile_manager/data/conversations/live_chat_repository.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/mobile_ui/connected/dashboard_session.dart';
import 'package:astrbot_mobile_manager/mobile_ui/conversations/live_chat_records.dart';
import 'package:astrbot_mobile_manager/mobile_ui/conversations/live_conversations_page.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:astrbot_mobile_manager/screens/connection/connection_screen.dart';
import 'package:astrbot_mobile_manager/services/connection_controller.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _field(String label) => find.byKey(ValueKey(label));
Finder _row(String label) => find.widgetWithText(PreviewRow, label);
Finder _text(String text) => find.text(text).hitTestable();
Finder _action(String title) =>
    find.widgetWithText(CupertinoDialogAction, title);

Future<void> _mount(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(390, 820),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    PreviewChrome(
      bottomInset: 0,
      theme: PreviewTheme.system,
      glassMode: GlassMode.solid,
      reduceTransparency: false,
      systemReduceTransparency: false,
      highContrast: false,
      child: CupertinoApp(
        theme: CupertinoThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: DefaultTextStyle(
          style: const TextStyle(
            color: CupertinoColors.systemRed,
            fontSize: 42,
            decoration: TextDecoration.underline,
          ),
          child: page,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String label, String choice) async {
  await _tap(tester, _row(label));
  await _tap(tester, find.widgetWithText(CupertinoActionSheetAction, choice));
}

Future<void> _pull(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getTopLeft(find.byType(CustomScrollView)) + const Offset(24, 160),
  );
  for (var i = 0; i < 4; i++) {
    await gesture.moveBy(const Offset(0, 106));
    await tester.pump(const Duration(milliseconds: 40));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

class _Recent extends Fake implements LiveChatRepository {
  int reads = 0;
  bool failRead = false;
  final deleted = <List<String>>[];
  final entries = [
    ChatSessionSummary.fromJson({'session_id': 'a', 'display_name': '测试会话 A'}),
    ChatSessionSummary.fromJson({'session_id': 'b', 'display_name': '测试会话 B'}),
  ];

  @override
  Future<List<ChatSessionSummary>> sessions({String? projectId}) async {
    reads++;
    if (failRead) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    return List.of(entries);
  }

  @override
  Future<int> deleteSessions(List<String> ids) async {
    deleted.add(ids);
    entries.removeWhere((entry) => entry.id == ids.first);
    return ids.length - 1;
  }

  @override
  Future<void> deleteSession(ChatSessionSummary entry) async {
    deleted.add([entry.id]);
    entries.remove(entry);
  }
}

class _Records extends Fake implements ChatRecordsRepository {
  final reads = <int>[];
  final deleted = <List<ConversationRecord>>[];
  final entries = <ConversationRecord>[
    (id: 'shared-id', origin: 'platform:one', title: '历史记录一', platform: null),
    (id: 'shared-id', origin: 'platform:two', title: '历史记录二', platform: null),
  ];

  @override
  Future<ConversationResults> conversations({
    required int page,
    String query = '',
    String? platform,
  }) async {
    reads.add(page);
    final matches = entries
        .where((entry) => entry.title.contains(query))
        .toList();
    return (
      items: page <= matches.length
          ? [matches[page - 1]]
          : <ConversationRecord>[],
      totalPages: matches.isEmpty ? 1 : matches.length,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> conversationMessages(
    ConversationRecord record,
  ) async => [];

  @override
  Future<int> deleteConversations(List<ConversationRecord> records) async {
    deleted.add(records);
    entries.removeWhere(records.contains);
    return 0;
  }
}

class _Session extends ChangeNotifier implements DashboardSession {
  @override
  final _Recent chat = _Recent();

  @override
  final _Records chatRecords = _Records();

  @override
  bool authenticated = true;

  @override
  int? refreshLease = 1;

  @override
  ConnectionChannel? get verifiedChannel => refreshLease == null
      ? null
      : (
          instanceId: 'fixture',
          address: Uri.parse('https://example.org'),
          generation: refreshLease!,
          certificateFingerprint: null,
        );

  void switchLease(int? lease) {
    refreshLease = lease;
    notifyListeners();
  }

  @override
  void writeChatDraft(String conversationId, String text) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'Form resolves Cupertino labels on a narrow $brightness screen',
      (tester) async {
        await _mount(
          tester,
          ConnectionScreen(onSave: (_, _) async {}),
          size: const Size(320, 660),
          brightness: brightness,
          textScale: 1.4,
        );
        final label = find.text('显示名称');
        final context = tester.element(label);
        final richText = tester.widget<RichText>(
          find.descendant(of: label, matching: find.byType(RichText)),
        );
        expect(richText.text.style?.fontSize, 17);
        expect(
          richText.text.style?.decoration,
          isNot(TextDecoration.underline),
        );
        expect(
          richText.text.style?.color,
          CupertinoTheme.of(context).textTheme.textStyle.color,
        );
        expect(
          tester.getBottomLeft(label).dy,
          lessThanOrEqualTo(tester.getTopLeft(_field('显示名称')).dy),
        );
        await tester.enterText(_field('显示名称'), '我的服务器');
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('SSH edit preserves saved key and collapsed forwarding values', (
    tester,
  ) async {
    const profile = ConnectionProfile(
      host: 'ssh.example.org',
      username: 'fixture',
      sshPort: 2202,
      authentication: Authentication.privateKey,
      dashboardHost: '10.12.0.2',
      dashboardPort: 6186,
    );
    const credentials = SshCredentials('key fixture', passphrase: 'key phrase');
    ConnectionProfile? saved;
    SshCredentials? savedCredentials;
    await _mount(
      tester,
      ConnectionScreen(
        profile: profile,
        credentials: credentials,
        connectOnSave: false,
        onSave: (profile, credentials) async {
          saved = profile;
          savedCredentials = credentials;
        },
      ),
    );
    expect(find.text('编辑服务器'), findsWidgets);
    expect(_field('SSH 端口'), findsNothing);
    expect(find.text('已保存私钥'), findsOneWidget);
    await _choose(tester, 'SSH 认证方式', '密码');
    await tester.enterText(_field('SSH 密码'), 'alternate');
    await _choose(tester, 'SSH 认证方式', '私钥');
    expect(
      tester.widget<CupertinoTextField>(_field('私钥口令')).controller!.text,
      credentials.passphrase,
    );
    await _tap(tester, find.text('高级设置'));
    expect(
      tester.widget<CupertinoTextField>(_field('SSH 端口')).keyboardType,
      TextInputType.number,
    );
    expect(find.text('2202'), findsOneWidget);
    expect(find.text('10.12.0.2'), findsOneWidget);
    expect(find.text('6186'), findsOneWidget);
    await _tap(tester, find.text('高级设置'));
    await _tap(tester, find.widgetWithText(CupertinoButton, '保存'));
    expect(saved?.toJson(), profile.toJson());
    expect(savedCredentials?.secret, credentials.secret);
    expect(savedCredentials?.passphrase, credentials.passphrase);
  });

  testWidgets(
    'Direct methods retain their own address and confirm trust before saving',
    (tester) async {
      ConnectionProfile? saved;
      await _mount(
        tester,
        ConnectionScreen(
          connectOnSave: false,
          onSave: (profile, credentials) async {
            expect(credentials, isNull);
            saved = profile;
          },
        ),
      );
      expect(find.text('添加服务器'), findsWidgets);
      await _choose(tester, '连接方式', 'HTTPS');
      await tester.enterText(_field('面板地址'), 'https://example.org');
      await _tap(tester, find.text('高级设置'));
      expect(
        tester.widget<CupertinoTextField>(_field('面板地址')).keyboardType,
        TextInputType.url,
      );
      final pin = List.filled(32, 'ab').join(':');
      await tester.enterText(_field('SHA-256 证书指纹'), pin);
      await _tap(tester, find.text('高级设置'));
      await _choose(tester, '连接方式', '局域网 / 组网 HTTP');
      expect(_field('SHA-256 证书指纹'), findsNothing);
      await tester.enterText(_field('面板地址'), 'http://100.64.5.1:6185');
      final save = find.widgetWithText(CupertinoButton, '保存');
      await tester.tap(save);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('该网络上的其他设备'), findsOneWidget);
      await _tap(tester, _action('取消'));
      expect(saved, isNull);
      await _choose(tester, '连接方式', 'HTTPS');
      expect(find.text('https://example.org'), findsOneWidget);
      expect(_field('SHA-256 证书指纹'), findsNothing);
      await tester.tap(save);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('向管理员核对证书'), findsOneWidget);
      await _tap(tester, _action('确认保存'));
      expect(saved?.address, Uri.parse('https://example.org/'));
      expect(saved?.certificateFingerprint, pin.replaceAll(':', ''));
    },
  );

  testWidgets(
    'Live recent list retries a failed read and confirms all delete paths',
    (tester) async {
      final session = _Session();
      addTearDown(session.dispose);
      await _mount(tester, LiveConversationsPage(session: session));
      await _tap(tester, _text('编辑'));
      await _tap(tester, _text('全选'));
      expect(find.text('已选 2 项'), findsOneWidget);
      await _tap(tester, _text('删除所选'));
      await _tap(tester, _action('取消'));
      expect(session.chat.deleted, isEmpty);
      expect(session.chat.reads, 1);
      expect(find.text('已选 2 项'), findsOneWidget);
      await _tap(tester, _text('删除所选'));
      await _tap(tester, _action('删除'));
      expect(session.chat.deleted, [
        ['a', 'b'],
      ]);
      expect(find.textContaining('1 项会话未删除'), findsOneWidget);
      await _tap(tester, _action('好'));
      expect(_row('测试会话 A'), findsNothing);

      session.chat.failRead = true;
      await _pull(tester);
      expect(_row('测试会话 B'), findsOneWidget);
      expect(_row('重试'), findsOneWidget);
      session.chat.failRead = false;
      await _tap(tester, _row('重试'));
      expect(_row('重试'), findsNothing);

      final row = _row('测试会话 B');
      await tester.longPress(row);
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(CupertinoActionSheetAction, '删除会话'),
      );
      await _tap(tester, _action('取消'));

      await tester.drag(row, const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('删除会话？'), findsOneWidget);
      await _tap(tester, _action('取消'));
      expect(row.hitTestable(), findsOneWidget);
      expect(session.chat.deleted, hasLength(1));

      await tester.drag(row, const Offset(-300, 0));
      await tester.pumpAndSettle();
      await _tap(tester, _action('删除'));
      expect(session.chat.deleted.last, ['b']);
      expect(_row('暂无会话'), findsOneWidget);
      final reads = session.chat.reads;
      await _pull(tester);
      expect(session.chat.reads, reads + 1);
    },
  );

  testWidgets(
    'Live recent ignores a delete confirmation from a previous lease',
    (tester) async {
      final session = _Session();
      addTearDown(session.dispose);
      await _mount(tester, LiveConversationsPage(session: session));
      await _tap(tester, _text('编辑'));
      await _tap(tester, _text('全选'));
      await _tap(tester, _text('删除所选'));
      session.switchLease(null);
      await tester.pumpAndSettle();
      expect(_row('面板连接中断'), findsOneWidget);
      expect(_row('测试会话 A'), findsOneWidget);
      session.switchLease(2);
      await tester.pumpAndSettle();
      await _tap(tester, _action('删除'));
      expect(session.chat.deleted, isEmpty);
      expect(find.text('已选 0 项'), findsOneWidget);
    },
  );

  testWidgets(
    'History preserves cross-page picks and reloads after writes only',
    (tester) async {
      final session = _Session();
      addTearDown(session.dispose);
      await _mount(
        tester,
        Builder(
          builder: (context) => PreviewPage(
            title: '会话',
            sections: [
              CupertinoButton(
                onPressed: () => openLiveHistoryList(context, session),
                child: const Text('打开历史会话'),
              ),
            ],
          ),
        ),
      );
      await _tap(tester, _text('打开历史会话'));
      await _tap(tester, _row('历史记录一'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(session.chatRecords.reads, [1]);
      await _tap(tester, _text('编辑'));
      await _tap(tester, _text('全选'));
      await _tap(tester, _row('下一页'));
      expect(find.text('已选 1 项'), findsOneWidget);
      await _tap(tester, _text('全选'));
      expect(find.text('已选 2 项'), findsOneWidget);
      await _tap(tester, _text('删除所选'));
      await _tap(tester, _action('删除'));
      expect(session.chatRecords.deleted.single.map((entry) => entry.origin), [
        'platform:one',
        'platform:two',
      ]);
      expect(find.text('第 1 / 1 页'), findsOneWidget);
      expect(_row('暂无记录'), findsOneWidget);
      expect(session.chatRecords.reads, [1, 2, 2, 1]);
    },
  );
}
