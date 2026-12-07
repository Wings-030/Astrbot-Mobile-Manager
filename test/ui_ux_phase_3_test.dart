// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/overview/log_repository.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_store.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/operation_pages.dart';
import 'package:astrbot_mobile_manager/mobile_ui/overview/log_console.dart';
import 'package:astrbot_mobile_manager/mobile_ui/overview/log_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 7, 12);
const _search = ValueKey('log-search');
final _console = find.byType(LogConsole);
final _list = find.descendant(
  of: _console,
  matching: find.byType(CustomScrollView),
);

DashboardLog _log(int index, {String? message, DateTime? at}) => DashboardLog(
  id: index,
  at: at ?? _now.add(Duration(seconds: index)),
  level: index.isEven ? 'INFO' : 'ERROR',
  message: message ?? 'Log row $index ${index.isEven ? "keep" : "skip"}',
);

class _Repository extends ChangeNotifier implements LogRepository {
  _Repository(List<DashboardLog> rows)
    : state = LogState(
        entries: rows,
        connection: LogConnection.live,
        now: _now,
      );

  @override
  LogState state;

  void setRows(
    List<DashboardLog> rows, {
    int generation = 0,
    LogConnection connection = LogConnection.live,
    bool error = false,
  }) {
    state = LogState(
      entries: rows,
      connection: connection,
      now: _now,
      historyGeneration: generation,
      historyProblem: error ? AstrBotApiProblem.unavailable : null,
    );
    notifyListeners();
  }
}

Future<void> _mount(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(402, 740),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    PreviewChrome(
      bottomInset: 64,
      theme: PreviewTheme.light,
      glassMode: GlassMode.solid,
      reduceTransparency: true,
      systemReduceTransparency: false,
      highContrast: false,
      child: CupertinoApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _row(int id) => find.byKey(ValueKey(id));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _option(WidgetTester tester, String label) async {
  await _tap(tester, find.bySemanticsLabel('日志选项'));
  final action = find.text(label);
  if (action.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
  }
  await _tap(tester, action);
}

ScrollPosition _position(WidgetTester tester) =>
    tester.widget<CustomScrollView>(_list).controller!.position;

void main() {
  testWidgets(
    'Latest stays at the bottom, while reading survives appends, eviction and filtering',
    (tester) async {
      final rows = List.generate(5000, (index) => _log(index));
      final repository = _Repository(rows);
      addTearDown(repository.dispose);
      await _mount(tester, LogPage(repository: repository));
      expect(_row(4999).hitTestable(), findsOneWidget);
      expect(_row(0), findsNothing);
      expect(
        find
            .descendant(of: _console, matching: find.byType(Text))
            .evaluate()
            .length,
        lessThan(100),
      );
      expect(
        tester.getCenter(_row(4998)).dy,
        lessThan(tester.getCenter(_row(4999)).dy),
      );

      repository.setRows([...rows.skip(1), _log(5000)]);
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, 0);
      expect(_row(5000).hitTestable(), findsOneWidget);
      await tester.drag(_list, const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('恢复跟随'), findsOneWidget);
      final location = _position(tester).pixels;
      expect(location, greaterThan(0));

      final retained = rows.reversed.firstWhere(
        (row) =>
            row.level == 'INFO' &&
            _row(row.id).hitTestable().evaluate().isNotEmpty,
      );
      final y = tester.getBottomLeft(_row(retained.id)).dy;
      repository.setRows([...rows.skip(4000), _log(5001)]);
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, location);
      expect(tester.getBottomLeft(_row(retained.id)).dy, y);

      await tester.enterText(find.byKey(_search), 'KEEP');
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(_row(retained.id)).dy, closeTo(y, 1));
      expect(find.textContaining('skip', findRichText: true), findsNothing);
      await _tap(tester, find.text('回到底部'));
      expect(_position(tester).pixels, _position(tester).minScrollExtent);
      expect(find.bySemanticsLabel('恢复跟随'), findsOneWidget);

      await tester.enterText(find.byKey(_search), '');
      await tester.pumpAndSettle();
      await _tap(tester, find.bySemanticsLabel('恢复跟随'));
      expect(_position(tester).pixels, 0);
      expect(_row(5001).hitTestable(), findsOneWidget);

      await _tap(tester, find.bySemanticsLabel('暂停跟随'));
      repository.setRows([], generation: 1, connection: LogConnection.offline);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('暂停跟随'), findsOneWidget);
      expect(find.text('没有匹配的日志'), findsOneWidget);
      expect(_row(5001), findsNothing);
    },
  );

  testWidgets(
    'Copy selection, display settings and horizontal scrolling share the console',
    (tester) async {
      final rows = [
        _log(0),
        _log(1, message: 'Failure\n  stack frame\n${'0123456789' * 30}'),
      ];
      final repository = _Repository(rows);
      addTearDown(repository.dispose);
      final clipboard = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _mount(tester, LogPage(repository: repository));

      final selection = tester.state<SelectableRegionState>(
        find.byType(SelectableRegion),
      );
      selection.selectAll(SelectionChangedCause.keyboard);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('恢复跟随'), findsOneWidget);
      selection.contextMenuButtonItems
          .firstWhere((item) => item.type == ContextMenuButtonType.copy)
          .onPressed!();
      await tester.pumpAndSettle();
      expect(clipboard.removeLast(), contains('Failure\n  stack frame'));

      await _option(tester, '选择日志');
      await _tap(tester, _row(1));
      await _tap(tester, _row(0));
      await _tap(tester, find.text('复制 2 条'));
      expect(clipboard.single, contains('Log row 0 keep'));
      expect(clipboard.single, contains('Failure\n  stack frame\n'));
      expect(
        clipboard.single.indexOf('Log row 0'),
        lessThan(clipboard.single.indexOf('Failure')),
      );
      await _tap(tester, find.text('完成选择'));

      await _option(tester, '字号 · 12');
      await _tap(tester, find.text('16'));
      expect(tester.widget<LogConsole>(_console).fontSize, 16);
      await _option(tester, '控制台主题');
      await _tap(tester, find.text('深色'));
      expect(tester.widget<LogConsole>(_console).theme, PreviewTheme.dark);
      await _option(tester, '关闭自动换行');
      final horizontal = find.descendant(
        of: _console,
        matching: find.byType(SingleChildScrollView),
      );
      final controller = tester
          .widget<SingleChildScrollView>(horizontal)
          .controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));
      await tester.drag(horizontal, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));

      await tester.tapAt(
        Offset(tester.getCenter(_console).dx, tester.getCenter(_row(1)).dy),
      );
      await tester.pumpAndSettle();
      expect(find.text('复制内容'), findsOneWidget);
      expect(find.byType(SelectableRegion), findsOneWidget);
      expect(find.text('查看 Trace'), findsNothing);
    },
  );

  testWidgets(
    'Live filters and diagnostics remain available with errors and compact layout',
    (tester) async {
      final repository = _Repository([
        _log(0, at: _now.subtract(const Duration(minutes: 10))),
        _log(1, at: _now),
      ]);
      addTearDown(repository.dispose);
      final exports = <int?>[];
      var reloads = 0;
      await _mount(
        tester,
        LogPage(
          repository: repository,
          onReload: () => reloads++,
          onExportArchive: (start) async => exports.add(start),
        ),
        size: const Size(700, 325),
      );
      await _option(tester, '时间范围');
      await _tap(tester, find.text('近 5 分钟'));
      expect(_row(0), findsNothing);
      expect(_row(1).hitTestable(), findsOneWidget);
      await _option(tester, '日志级别');
      await _tap(tester, find.text('INFO'));
      expect(find.text('没有匹配的日志'), findsOneWidget);
      final start =
          DateTime.now()
              .subtract(const Duration(minutes: 5))
              .millisecondsSinceEpoch ~/
          1000;
      await _option(tester, '导出脱敏 ZIP · 按时间');
      expect(exports.single, closeTo(start, 2));
      repository.setRows(repository.state.entries, error: true);
      await tester.pumpAndSettle();
      await _option(tester, '连接状态');
      expect(find.textContaining('历史日志读取失败'), findsOneWidget);
      await _tap(tester, find.text('重新读取日志'));
      expect(reloads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Demo entry exposes dense stacks and opens their real sample Trace',
    (tester) async {
      final store = DemoStore();
      addTearDown(store.dispose);
      await _mount(
        tester,
        Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => openManagedLogs(context, store),
                child: const Text('运行日志'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('运行日志'));
      expect(find.text('离线样例'), findsOneWidget);
      final console = tester.widget<LogConsole>(_console);
      expect(console.entries.length, greaterThan(64));
      final stack = find.textContaining(
        'Traceback (most recent call last)',
        findRichText: true,
      );
      expect(stack.hitTestable(), findsOneWidget);
      await _tap(tester, stack);
      await _tap(tester, find.text('查看 Trace'));
      expect(find.text('模型调用'), findsOneWidget);
    },
  );
}
