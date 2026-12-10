// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_data.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_management.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_store.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/managed_form.dart';
import 'package:astrbot_mobile_manager/mobile_ui/preview_app.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _row(String label) => find.widgetWithText(PreviewRow, label);
Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey('managed-field-$key')),
  matching: find.byType(CupertinoTextField),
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

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _launch(WidgetTester tester, String tab) async {
  await tester.binding.setSurfaceSize(const Size(420, 860));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(const MobilePreviewApp());
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(ValueKey('tab-$tab')));
}

Finder _choice(String text) => find.descendant(
  of: find.byType(CupertinoActionSheet),
  matching: find.text(text),
);

Finder _switch(String text) => find.descendant(
  of: find.widgetWithText(ManagedSwitch, text),
  matching: find.byType(CupertinoSwitch),
);

void main() {
  testWidgets(
    'Demo overview refreshes a profile renamed or deleted in Configuration',
    (tester) async {
      await _launch(tester, '概览');
      await _tap(tester, _row('配置档案'));
      await _tap(tester, _choice('简洁回复'));
      await _tap(tester, _row('对话模型'));
      await _tap(tester, _row('chat-demo'));
      await _tap(tester, find.text('保存'));
      await _tap(tester, _row('回退模型'));
      await _tap(tester, _row('vision-demo'));
      await _tap(tester, find.text('保存'));
      expect(tester.widget<PreviewRow>(_row('配置档案')).value, '简洁回复');

      final configuration = find.byKey(const ValueKey('tab-配置'));
      final overview = find.byKey(const ValueKey('tab-概览'));
      await _tap(tester, configuration);
      await _tap(tester, _row('配置档案'));
      await _tap(tester, _row('简洁回复'));
      await _tap(tester, _row('编辑配置'));
      await tester.enterText(_field('name'), '精简答复');
      await _tap(tester, find.text('保存'));
      await _tap(tester, overview);
      expect(tester.widget<PreviewRow>(_row('配置档案')).value, '精简答复');
      expect(tester.widget<PreviewRow>(_row('对话模型')).value, 'chat-demo');
      expect(tester.widget<PreviewRow>(_row('回退模型')).value, 'vision-demo');

      await _tap(tester, configuration);
      await _tap(tester, _row('删除配置'));
      await _tap(tester, find.widgetWithText(CupertinoDialogAction, '删除'));
      await _tap(tester, overview);
      expect(tester.widget<PreviewRow>(_row('配置档案')).value, '默认配置');
      expect(tester.widget<PreviewRow>(_row('对话模型')).value, '自动选择');
      expect(tester.widget<PreviewRow>(_row('回退模型')).value, '未设置');
    },
  );

  testWidgets(
    'Alkaid collections can import, search and delete independently',
    (tester) async {
      await _launch(tester, '扩展');
      await _tap(tester, _row('插件页面'));
      await _tap(tester, _row('Alkaid 知识库样例'));
      expect(_row('项目资料库'), findsNothing);

      await _tap(tester, _row('新建集合'));
      await tester.enterText(_field('name'), '演示集合');
      await _tap(tester, find.text('保存'));
      await _tap(tester, _row('导入文档'));
      await _tap(tester, _choice('选择样例文件'));
      await _tap(tester, _choice('会议纪要.txt'));
      await tester.pump(DemoManagementStore.importInterval * 4);
      await tester.pumpAndSettle();
      expect(_row('会议纪要.txt'), findsOneWidget);

      await _tap(tester, _row('检索'));
      await tester.enterText(find.byType(CupertinoSearchTextField), '周报将在');
      await tester.pumpAndSettle();
      expect(_row('会议纪要.txt'), findsOneWidget);
      await _back(tester);
      await _tap(tester, _row('删除集合'));
      await _tap(tester, find.widgetWithText(CupertinoDialogAction, '删除'));
      expect(_row('暂无集合'), findsOneWidget);
    },
  );

  test('Management changes update overview, activity replay and session dependencies', () {
    final store = DemoStore();
    addTearDown(store.dispose);
    final management = store.management;
    final plugin = management
        .items(ManagedKind.plugin)
        .firstWhere((entry) => entry.name == '待办清单');
    expect(store.snapshot.enabledPlugins, 12);
    management.setEnabled(plugin.id, true);
    expect(store.snapshot.enabledPlugins, 13);
    management.setTraceEnabled(false);
    final traces = management.traces.length;
    final job = management.items(ManagedKind.job).single;
    expect(management.nextJob(job), store.now.add(const Duration(minutes: 1)));
    store.advance(const Duration(minutes: 1));
    store.advance(Duration.zero);
    expect(
      management.logs.where((event) => event.message == '收到 3 条样例消息'),
      hasLength(1),
    );
    expect(
      management.logs.where((event) => event.message.contains('样例定时任务已执行')),
      hasLength(1),
    );
    expect(management.traces, hasLength(traces));
    management.setEnabled(job.id, false);
    expect(management.nextJob(management.item(job.id)!), isNull);
    final platform = management.items(ManagedKind.platform).first;
    management.receivePlatformCallback(platform.id);
    expect(management.platformCallbacks(platform.id), 0);
    management.registerPlatform(platform.id);
    management.receivePlatformCallback(platform.id);
    expect(management.platformCallbacks(platform.id), 1);
    final route = management.items(ManagedKind.route).single;
    final profile = management.items(ManagedKind.profile).last;
    management.save(ManagedKind.route, route.id, {
      ...route.values,
      'profile': profile.id,
    });
    final session = store.chat.sessions.first;
    expect(store.chat.effectiveConfiguration(session), profile.name);
    final provider = management.items(ManagedKind.provider).first;
    management.setEnabled(provider.id, false);
    expect(store.chat.effectiveModel(session), '视觉模型');
    final tool = management.items(ManagedKind.tool).first;
    expect(management.chatRetrievalEnabled, isTrue);
    management.setEnabled(tool.id, false);
    expect(management.chatRetrievalEnabled, isFalse);
    store.advance(const Duration(minutes: 1));
    management.setEnabled(plugin.id, false);
    expect(store.snapshot.enabledPlugins, 13);
    store.selectScenario(DemoScenario.empty);
    expect(management.items(ManagedKind.platform), isEmpty);
    expect(management.item(plugin.id), isNull);
  });

  testWidgets(
    'Plugin market installs an editable plugin and installed detail syncs overview',
    (tester) async {
      await _launch(tester, '扩展');
      await _tap(tester, _row('已安装插件'));
      await _tap(tester, _row('待办清单'));
      expect(tester.widget<CupertinoSwitch>(_switch('启用')).value, isFalse);
      await _tap(tester, _switch('启用'));
      await _tap(tester, find.byKey(const ValueKey('tab-概览')));
      await tester.dragUntilVisible(
        find.text('13 个').hitTestable(),
        find.byType(CustomScrollView),
        const Offset(0, -220),
      );
      expect(find.text('13 个'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('tab-扩展')));
      await _back(tester);
      await _tap(tester, _row('待办清单'));
      expect(tester.widget<CupertinoSwitch>(_switch('启用')).value, isTrue);
      await _back(tester);
      await _back(tester);
      await _tap(tester, _row('插件市场'));
      await _tap(tester, _row('分类'));
      await _tap(tester, _choice('生产力'));
      await _tap(tester, _row('周报助手'));
      await _tap(tester, _row('安装样例'));
      await _tap(tester, find.text('好'));
      await _tap(tester, _row('打开已安装详情'));
      await _tap(tester, _row('编辑配置'));
      await _tap(tester, _row('日志级别'));
      await _tap(tester, _choice('DEBUG'));
      await _tap(tester, find.text('保存'));
      expect(tester.widget<PreviewRow>(_row('日志级别')).detail, 'DEBUG');
    },
  );

  testWidgets(
    'Platform validation, discard, timeout and retry are visible from normal routes',
    (tester) async {
      await _launch(tester, '配置');
      await _tap(tester, _row('消息平台'));
      await _tap(tester, _row('新建平台'));
      await _tap(tester, find.text('保存'));
      expect(find.text('请输入或选择名称'), findsOneWidget);
      await tester.enterText(_field('name'), '课堂平台');
      await tester.enterText(_field('timeout'), '0');
      await _tap(tester, find.text('保存'));
      expect(find.textContaining('最小值为 1'), findsWidgets);
      await _tap(tester, find.text('取消'));
      await _tap(tester, find.text('继续编辑'));
      await tester.enterText(_field('timeout'), '15');
      await _tap(tester, find.text('保存'));
      expect(tester.widget<PreviewRow>(_row('超时（秒）')).detail, '15');
      await _tap(tester, _row('连接测试'));
      await _tap(tester, _choice('模拟请求超时'));
      expect(find.text('连接测试失败：样例请求超时'), findsOneWidget);
      await _tap(tester, _row('连接测试'));
      await _tap(tester, _choice('模拟连接成功'));
      expect(find.text('连接测试成功'), findsOneWidget);
      await _tap(tester, _row('编辑配置'));
      await tester.enterText(_field('name'), '应被丢弃');
      await tester.pump();
      await _back(tester);
      await _tap(tester, find.text('放弃修改'));
      expect(find.text('课堂平台'), findsWidgets);
      expect(find.text('应被丢弃'), findsNothing);
    },
  );

  testWidgets(
    'Knowledge import reports progress, opens an indexed document and removes a chunk',
    (tester) async {
      await _launch(tester, '扩展');
      await _tap(tester, _row('知识库'));
      await _tap(tester, _row('项目资料库'));
      await _tap(tester, _row('导入文档'));
      await _tap(tester, _choice('选择样例文件'));
      await _tap(tester, _choice('会议纪要.txt'));
      await tester.pump(DemoManagementStore.importInterval);
      expect(find.textContaining('处理中'), findsOneWidget);
      await tester.pump(DemoManagementStore.importInterval * 4);
      await _tap(tester, _row('会议纪要.txt'));
      await _tap(tester, _row('分块 1'));
      expect(find.textContaining('周报将在周五发布'), findsOneWidget);
      await _back(tester);
      await _back(tester);
      await _tap(tester, _row('检索'));
      final input = find.descendant(
        of: find.byKey(const ValueKey('knowledge-query')),
        matching: find.byType(CupertinoTextField),
      );
      await tester.enterText(input, '周报将在');
      await tester.pumpAndSettle();
      await _tap(tester, _row('会议纪要.txt'));
      expect(find.text('命中分块'), findsOneWidget);
      await _tap(tester, _row('分块 1'));
      await _tap(tester, _row('删除分块'));
      await _tap(tester, find.text('删除'));
      await _back(tester);
      expect(find.text('没有匹配的分块'), findsOneWidget);
    },
  );

  testWidgets(
    'Filtering logs preserves the search on return from a Trace span',
    (tester) async {
      await _launch(tester, '概览');
      await _tap(tester, _row('运行日志'));
      await _tap(tester, find.text('全部级别'));
      await _tap(tester, _choice('ERROR'));
      final search = find.byKey(const ValueKey('log-search'));
      await tester.enterText(search, '模型请求');
      await tester.pumpAndSettle();
      final timeout = find.textContaining('模型请求超时', findRichText: true);
      expect(find.textContaining('服务启动完成', findRichText: true), findsNothing);
      await _tap(tester, timeout);
      await _tap(tester, _row('查看 Trace'));
      await _tap(tester, _row('模型调用'));
      expect(find.textContaining('样例模型超时'), findsOneWidget);
      await _back(tester);
      await _back(tester);
      await _back(tester);
      expect(
        tester.widget<CupertinoSearchTextField>(search).controller?.text,
        '模型请求',
      );
      await _tap(tester, find.bySemanticsLabel('日志选项'));
      await _tap(tester, find.text('导出样例日志'));
      expect(find.textContaining('级别：ERROR'), findsOneWidget);
      expect(find.textContaining('搜索：模型请求'), findsOneWidget);
      expect(find.textContaining('服务启动完成'), findsNothing);
    },
  );
}
