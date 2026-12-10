// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/main_preview.dart' as preview;
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/conversations/chat_controls.dart';
import 'package:astrbot_mobile_manager/mobile_ui/conversations/chat_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_chat.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _draft = ValueKey('chat-draft');
const _send = ValueKey('chat-send');
const _stop = ValueKey('chat-stop');
const _partial = '我先整理这次请求。';

Finder _icon(String label) => find.byWidgetPredicate(
  (widget) => widget is ChatIconButton && widget.label == label,
);
Finder _row(String label) => find.widgetWithText(PreviewRow, label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(finder);
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) =>
    _tap(tester, find.byKey(ValueKey('tab-$label')));

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _launch(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(420, 850));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  preview.main();
  await tester.pumpAndSettle();
  await _tab(tester, '更多');
  await _tap(tester, _row('会话与聊天'));
}

String _draftValue(WidgetTester tester) =>
    tester.widget<CupertinoTextField>(find.byKey(_draft)).controller!.text;

void main() {
  testWidgets(
    'Scripted failures, reconnect and cancellation preserve the reply cursor',
    (tester) async {
      final store = DemoChatStore();
      try {
        final session = store.createSession();
        store.updateDraft(session.id, '断线样例');
        store.selectReplyMode(session.id, DemoReplyMode.disconnect);
        store.send(session.id);
        await tester.pump(DemoChatStore.replyInterval * 2);
        expect(session.replyStatus, DemoReplyStatus.interrupted);
        expect(session.messages.last.text, _partial);
        final messageId = session.messages.last.id;
        await tester.pump(const Duration(seconds: 2));
        expect(session.messages.last.text, _partial);
        store.reconnect(session.id);
        await tester.pump(DemoChatStore.replyInterval * 2);
        expect(session.messages.last.id, messageId);
        expect(session.messages.last.hasTool, isTrue);
        expect(
          RegExp(_partial).allMatches(session.messages.last.text),
          hasLength(1),
        );

        store.updateDraft(session.id, '失败样例');
        store.selectReplyMode(session.id, DemoReplyMode.fail);
        store.send(session.id);
        await tester.pump(DemoChatStore.replyInterval * 2);
        expect(session.replyStatus, DemoReplyStatus.failed);
        store.retry(session.id);
        await tester.pump(DemoChatStore.replyInterval * 3);
        expect(session.replyStatus, DemoReplyStatus.complete);

        store.updateDraft(session.id, '会被清空的回复');
        store.send(session.id);
        store.attach(session.id, DemoChatFile.meeting);
        store.reset(const []);
        await tester.pump(const Duration(seconds: 3));
        expect(store.sessions, isEmpty);
      } finally {
        store.dispose();
      }
    },
  );

  testWidgets(
    'Draft, streamed stop and retry, tool result, plugin action and branch work together',
    (tester) async {
      await _launch(tester);
      await _tap(tester, _icon('新建会话'));
      await tester.enterText(find.byKey(_draft), '整理项目周报');
      await _tab(tester, '概览');
      await _tab(tester, '更多');
      expect(_draftValue(tester), '整理项目周报');

      await _tap(tester, find.text('对话模型'));
      await _tap(tester, find.text('快速模型'));
      await _tap(tester, find.byKey(_send));
      await tester.pump(DemoChatStore.replyInterval);
      expect(find.text(_partial), findsOneWidget);
      await _tap(tester, find.byKey(_stop));
      await tester.pump(DemoChatStore.replyInterval * 3);
      expect(find.text('已停止'), findsOneWidget);
      expect(find.text('工具结果'), findsNothing);
      await _tap(tester, find.text('重新生成'));
      await tester.pump(DemoChatStore.replyInterval * 3);
      await _tap(tester, find.text('工具结果'));
      expect(find.widgetWithText(PreviewRow, '快速模型'), findsOneWidget);
      await _back(tester);

      await _tap(tester, find.text('检查清单 · 插件卡片'));
      await _tap(tester, _row('添加到检查清单'));
      expect(find.text('正在保存…'), findsOneWidget);
      await tester.pump(DemoChatStore.pluginDelay);
      expect(find.text('已添加到清单'), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.text('检查清单 · 插件卡片'));
      expect(find.text('已添加到清单'), findsOneWidget);
      await _back(tester);

      final page = tester.widget<ChatPage>(find.byType(ChatPage));
      final session = page.store.session(page.id)!;
      final source = session.messages.last.id;
      await _tap(
        tester,
        find.descendant(
          of: find.byKey(ValueKey(source)),
          matching: _icon('消息操作'),
        ),
      );
      await _tap(tester, find.text('从此消息创建分支'));
      expect(find.text('分支 1'), findsOneWidget);
      final branch = page.store.branches(page.id).single;
      await tester.enterText(find.byKey(_draft), '只在分支里发送');
      await _tap(tester, find.byKey(_send));
      await tester.pump(DemoChatStore.replyInterval * 3);
      expect(find.text('只在分支里发送'), findsOneWidget);
      await tester.enterText(find.byKey(_draft), '离开时停止分支回复');
      await _tap(tester, find.byKey(_send));
      await _back(tester);
      expect(branch.replyStatus, DemoReplyStatus.stopped);
      expect(find.text('只在分支里发送'), findsNothing);
      expect(session.messages, hasLength(2));
    },
  );

  testWidgets(
    'Local attachment supports cancel and retry and voice and workbench can fill the draft',
    (tester) async {
      await _launch(tester);
      await _tap(tester, _icon('新建会话'));
      await _tap(tester, _icon('添加附件'));
      await _tap(tester, find.text('会议纪要.txt'));
      await tester.pump(DemoChatStore.uploadInterval);
      expect(
        find.textContaining(RegExp(r'会议纪要.txt · 上传 (25|50|75)%')),
        findsOneWidget,
      );
      await _tap(tester, find.text('取消上传'));
      expect(find.text('会议纪要.txt · 已取消上传'), findsOneWidget);
      await _tap(tester, find.text('重试上传'));
      await tester.pump(DemoChatStore.uploadInterval * 4);
      expect(find.text('会议纪要.txt · 已就绪'), findsOneWidget);
      await _tap(tester, find.byKey(_send));
      await tester.pump(DemoChatStore.replyInterval * 3);
      await _tap(tester, find.text('会议纪要.txt'));
      expect(find.textContaining('确定周报结构'), findsOneWidget);
      await _back(tester);

      await _tap(tester, _icon('实时对话'));
      await _tap(tester, _row('开始实时对话'));
      expect(find.text('正在连接'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 800));
      await _tap(tester, _row('发送样例语音'));
      await _tap(tester, _row('插话'));
      expect(find.text('已插话'), findsOneWidget);
      await _tap(tester, _row('使用样例转写'));
      expect(_draftValue(tester), '请把会议纪要整理为三个行动项。');
      await _tap(tester, _icon('聊天工作台'));
      await _tap(tester, _row('使用样例'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(CupertinoActionSheet),
          matching: find.text('检查清单.txt'),
        ),
      );
      await _tap(tester, _row('填入草稿'));
      expect(_draftValue(tester), contains('请把会议纪要整理为三个行动项。\n演示检查清单'));
      await _tap(tester, _icon('聊天工作台'));
      expect(find.widgetWithText(PreviewRow, '使用样例'), findsOneWidget);
      expect(tester.widget<PreviewRow>(_row('使用样例')).value, '检查清单.txt');
    },
  );

  testWidgets(
    'Projects organize conversations and history can filter, edit, export and batch delete',
    (tester) async {
      await _launch(tester);
      await _tap(tester, _row('项目'));
      await _tap(tester, _row('周报与资料'));
      await _tap(tester, _row('工作区文件'));
      await _tap(tester, _row('资料'));
      await _tap(tester, _row('会议纪要.txt'));
      expect(find.textContaining('确定周报结构'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await _back(tester);
      }

      await _tap(tester, _row('历史会话'));
      await _tap(tester, _row('平台'));
      await _tap(tester, find.text('微信'));
      expect(find.text('每周资讯整理'), findsNothing);
      await _tap(tester, _row('旅行清单'));
      await _tap(tester, _icon('会话操作'));
      await _tap(tester, find.text('重命名'));
      await tester.enterText(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.byType(CupertinoTextField),
        ),
        '新的旅行清单',
      );
      await _tap(tester, find.text('保存'));
      expect(find.text('新的旅行清单'), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.text('编辑'));
      expect(find.byIcon(CupertinoIcons.circle), findsNWidgets(2));
      await _tap(tester, find.text('全选'));
      expect(find.text('已选 2 项'), findsOneWidget);
      await _tap(tester, find.text('取消全选'));
      expect(find.text('已选 0 项'), findsOneWidget);
      await _tap(tester, find.text('完成'));
      expect(find.text('已选 0 项'), findsNothing);
      await _tap(tester, find.text('编辑'));
      await _tap(tester, find.text('全选'));
      await _tap(tester, find.text('导出所选'));
      expect(find.textContaining('# 新的旅行清单'), findsOneWidget);
      expect(find.textContaining('# 插件配置笔记'), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.text('删除所选'));
      await _tap(tester, find.text('取消'));
      expect(find.text('插件配置笔记'), findsOneWidget);
      await _tap(tester, find.text('删除所选'));
      await _tap(tester, find.text('删除'));
      expect(find.text('暂无会话'), findsOneWidget);
    },
  );
}
