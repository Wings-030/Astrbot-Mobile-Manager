// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../data/overview/log_repository.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import 'log_console.dart';

class LogPage extends StatefulWidget {
  const LogPage({
    super.key,
    required this.repository,
    this.onVisibilityChanged,
    this.onReload,
    this.onAdvance,
    this.onOpenTrace,
    this.onExportArchive,
    this.exporting = false,
  });

  final LogRepository repository;
  final ValueChanged<bool>? onVisibilityChanged;
  final VoidCallback? onReload;
  final VoidCallback? onAdvance;
  final void Function(BuildContext, int)? onOpenTrace;
  final Future<void> Function(int? startTime)? onExportArchive;
  final bool exporting;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  static const _periods = {
    0: '全部时间',
    5: '近 5 分钟',
    15: '近 15 分钟',
    60: '近 1 小时',
    1440: '近 24 小时',
  };
  final _console = GlobalKey<LogConsoleState>();
  final _search = TextEditingController();
  final _selected = <int>{};
  late final AppLifecycleListener _lifecycle;
  late LogState _live;
  LogState? _paused;
  bool _routeVisible = false;
  bool _pauseScheduled = false;
  bool _selecting = false;
  bool _copied = false;
  bool _wrap = true;
  double _fontSize = 12;
  PreviewTheme _theme = PreviewTheme.system;
  String? _level;
  int _period = 0;
  ({List<DashboardLog> entries, DateTime? begin, String? level, String query})?
  _filter;
  List<DashboardLog> _matches = const [];

  bool get _sample => _live.connection == LogConnection.sample;
  bool get _canReload =>
      widget.onReload != null &&
      _live.connection != LogConnection.offline &&
      _live.connection != LogConnection.connecting;
  bool get _canExport =>
      !widget.exporting &&
      (_sample ||
          widget.onExportArchive != null &&
              _live.connection != LogConnection.offline);
  String get _exportLabel => _sample
      ? '导出样例日志'
      : widget.exporting
      ? '正在导出诊断包'
      : '导出诊断包';

  @override
  void initState() {
    super.initState();
    _live = widget.repository.state;
    widget.repository.addListener(_readLogs);
    _lifecycle = AppLifecycleListener(
      onStateChange: (_) => _reportVisibility(),
    );
  }

  @override
  void didUpdateWidget(LogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != oldWidget.repository) {
      oldWidget.repository.removeListener(_readLogs);
      widget.repository.addListener(_readLogs);
      _updateLogs(widget.repository.state);
    }
  }

  void _readLogs() => setState(() => _updateLogs(widget.repository.state));

  void _updateLogs(LogState state) {
    if (state.historyGeneration != _live.historyGeneration) {
      _paused = null;
      _selecting = false;
      _selected.clear();
      _copied = false;
      _filter = null;
      _matches = const [];
    }
    _live = state;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reportVisibility();
    });
  }

  void _reportVisibility() => widget.onVisibilityChanged?.call(
    _routeVisible &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
  );

  @override
  void dispose() {
    widget.repository.removeListener(_readLogs);
    _lifecycle.dispose();
    _search.dispose();
    super.dispose();
  }

  List<DashboardLog> _filteredLogs(LogState state) {
    final query = _search.text.trim().toLowerCase();
    final begin = _period == 0
        ? null
        : state.now.subtract(Duration(minutes: _period));
    if (begin == null && _level == null && query.isEmpty) {
      _filter = null;
      _matches = const [];
      return state.entries;
    }
    final filter = (
      entries: state.entries,
      begin: begin,
      level: _level,
      query: query,
    );
    if (filter != _filter) {
      _filter = filter;
      final search = query.isEmpty
          ? null
          : RegExp(RegExp.escape(query), caseSensitive: false);
      _matches = state.entries
          .where(
            (entry) =>
                (begin == null || !entry.at.isBefore(begin)) &&
                (_level == null || entry.level == _level) &&
                (search == null ||
                    search.hasMatch(entry.message) ||
                    (entry.source != null && search.hasMatch(entry.source!))),
          )
          .toList(growable: false);
    }
    return _matches;
  }

  void _browse() {
    if (_paused != null || _pauseScheduled) return;
    _pauseScheduled = true;
    final snapshot = _live;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pauseScheduled = false;
      if (mounted &&
          _paused == null &&
          _live.historyGeneration == snapshot.historyGeneration) {
        setState(() => _paused = snapshot);
      }
    });
  }

  void _toggleFollow() => setState(() {
    if (_paused == null) {
      _paused = _live;
    } else {
      _paused = null;
      _selecting = false;
      _selected.clear();
      _copied = false;
    }
  });

  void _toggleSelection() => setState(() {
    _selecting = !_selecting;
    if (_selecting) _paused ??= _live;
    _selected.clear();
    _copied = false;
  });

  void _filtersChanged(VoidCallback change) => setState(() {
    change();
    _selected.clear();
    _copied = false;
  });

  @override
  Widget build(BuildContext context) {
    final chrome = PreviewChrome.of(context);
    final entries = _filteredLogs(_paused ?? _live);
    final status = switch (_live.connection) {
      LogConnection.sample => '离线样例',
      LogConnection.stopped => '实时订阅已暂停',
      LogConnection.offline => '连接中断',
      LogConnection.connecting =>
        _live.historyLoading ? '正在读取历史日志' : '正在连接实时日志',
      LogConnection.live => '正在接收实时日志',
      LogConnection.interrupted => '实时日志连接中断',
    };
    final hasProblem =
        _live.historyProblem != null ||
        _live.liveProblem != null ||
        _live.hasOversizedEntries;
    final statusColor = switch (_live.connection) {
      _ when hasProblem => CupertinoColors.systemOrange,
      LogConnection.live => CupertinoColors.systemGreen,
      LogConnection.offline ||
      LogConnection.interrupted => CupertinoColors.systemRed,
      _ => CupertinoColors.secondaryLabel,
    };
    final statusText = hasProblem && _live.historyProblem != null
        ? '$status · 历史读取失败'
        : status;
    final media = MediaQuery.of(context);
    final largeTitle = media.size.height - media.viewInsets.bottom >= 600;
    final navBackground = chrome.opaque
        ? CupertinoColors.systemGroupedBackground
        : null;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ChatIconButton(
          label: _paused == null ? '暂停跟随' : '恢复跟随',
          icon: _paused == null
              ? CupertinoIcons.pause_fill
              : CupertinoIcons.play_fill,
          onPressed: _toggleFollow,
        ),
        ChatIconButton(
          label: '日志选项',
          icon: CupertinoIcons.ellipsis,
          onPressed: () => _openOptions(entries, status),
        ),
      ],
    );

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: largeTitle
          ? CupertinoNavigationBar.large(
              largeTitle: const Text('日志'),
              trailing: actions,
              border: null,
              backgroundColor: navBackground,
              enableBackgroundFilterBlur: !chrome.opaque,
              transitionBetweenRoutes: !media.disableAnimations,
            )
          : CupertinoNavigationBar(
              middle: const Text('日志'),
              trailing: actions,
              border: null,
              backgroundColor: navBackground,
              enableBackgroundFilterBlur: !chrome.opaque,
              transitionBetweenRoutes: !media.disableAnimations,
            ),
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.symmetric(horizontal: PreviewStyle.pageInset),
        child: Padding(
          padding: EdgeInsets.only(top: 4, bottom: chrome.bottomInset),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxHeight < 210 + media.textScaler.scale(45);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CupertinoSearchTextField(
                    key: const ValueKey('log-search'),
                    controller: _search,
                    placeholder: '搜索日志',
                    onChanged: (_) => _filtersChanged(() {}),
                  ),
                  if (!compact)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 10,
                          children: [
                            _filterButton(_level ?? '全部级别', _chooseLevel),
                            _filterButton(_periods[_period]!, _choosePeriod),
                          ],
                        ),
                        if (hasProblem)
                          _button(
                            _live.historyProblem != null
                                ? statusText
                                : '$status · 查看反馈',
                            () => _showStatus(status),
                            color: statusColor.resolveFrom(context),
                          )
                        else
                          Text(
                            status,
                            style: TextStyle(
                              color: statusColor.resolveFrom(context),
                              fontSize: 13,
                            ),
                          ),
                      ],
                    )
                  else
                    const SizedBox(height: 6),
                  Expanded(
                    child: LogConsole(
                      key: _console,
                      entries: entries,
                      sample: _sample,
                      following: _paused == null,
                      wrap: _wrap,
                      fontSize: _fontSize,
                      theme: _theme,
                      selecting: _selecting,
                      selected: _selected,
                      filter: (
                        _live.historyGeneration,
                        _level,
                        _period,
                        _search.text,
                      ),
                      emptyMessage: _live.historyLoading ? '正在读取日志' : '没有匹配的日志',
                      onBrowse: _browse,
                      onEntry: _openEntry,
                    ),
                  ),
                  if (!compact)
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: _selecting
                                ? _button(
                                    _copyLabel,
                                    _selected.isEmpty
                                        ? null
                                        : () => _copy(entries),
                                  )
                                : _button(
                                    _exportLabel,
                                    _canExport ? () => _export(entries) : null,
                                  ),
                          ),
                        ),
                        Flexible(
                          child: _selecting
                              ? _button('完成选择', _toggleSelection)
                              : _paused != null
                              ? _button('回到底部', _jumpToBottom)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback? onPressed, {Color? color}) =>
      CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: Size.square(PreviewStyle.targetSize),
        onPressed: onPressed,
        child: Text(label, style: TextStyle(fontSize: 14, color: color)),
      );

  Widget _filterButton(String label, VoidCallback onPressed) => CupertinoButton(
    padding: EdgeInsets.zero,
    minimumSize: Size.square(PreviewStyle.targetSize),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: 4),
        const ExcludeSemantics(
          child: Icon(CupertinoIcons.chevron_down, size: 10),
        ),
      ],
    ),
  );

  Future<void> _chooseLevel() async {
    final levels = {
      'TRACE',
      'DEBUG',
      'INFO',
      'SUCCESS',
      'WARN',
      'WARNING',
      'ERROR',
      'CRITICAL',
      for (final entry in (_paused ?? _live).entries) entry.level,
    };
    final level = await chatOptions(context, '日志级别', {
      '': '全部级别',
      for (final level in levels) level: level,
    });
    if (mounted && level != null) {
      _filtersChanged(() => _level = level.isEmpty ? null : level);
    }
  }

  Future<void> _choosePeriod() async {
    final period = await chatOptions(context, '时间范围', _periods);
    if (mounted && period != null) _filtersChanged(() => _period = period);
  }

  Future<void> _openOptions(List<DashboardLog> entries, String status) async {
    final action = await chatOptions<VoidCallback>(context, '日志选项', {
      _chooseLevel: '日志级别',
      _choosePeriod: '时间范围',
      _chooseFontSize: '字号 · ${_fontSize.round()}',
      _toggleWrap: _wrap ? '关闭自动换行' : '开启自动换行',
      _chooseTheme: '控制台主题',
      if (_selecting || entries.isNotEmpty)
        _toggleSelection: _selecting ? '完成选择' : '选择日志',
      if (_selected.isNotEmpty) () => _copy(entries): _copyLabel,
      if (_paused != null) _jumpToBottom: '回到底部',
      if (_canExport)
        () => _export(entries): _sample ? _exportLabel : '导出脱敏 ZIP · 按时间',
      if (_canReload) widget.onReload!: '重新读取日志',
      ?widget.onAdvance: '推进 1 分钟',
      () => _showStatus(status): '连接状态',
    });
    if (mounted) action?.call();
  }

  void _toggleWrap() => setState(() => _wrap = !_wrap);

  Future<void> _chooseFontSize() async {
    final size = await chatOptions(context, '字号', {
      for (final size in [10.0, 12.0, 14.0, 16.0, 18.0])
        size: '${size.round()}',
    });
    if (mounted && size != null) setState(() => _fontSize = size);
  }

  Future<void> _chooseTheme() async {
    final theme = await chatOptions(context, '控制台主题', {
      PreviewTheme.system: '跟随应用',
      PreviewTheme.light: '浅色',
      PreviewTheme.dark: '深色',
    });
    if (mounted && theme != null) setState(() => _theme = theme);
  }

  void _jumpToBottom() => _console.currentState?.jumpToBottom();

  Future<void> _showStatus(String status) async {
    final retry = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(status),
        content: Text(
          [
            if (_live.historyProblem case final error?)
              '历史日志读取失败\n${error.message}',
            if (_live.liveProblem case final error?) '实时日志\n${error.message}',
            if (_live.hasOversizedEntries) '有单条日志超出本机缓冲预算，可在诊断包中查看。',
          ].join('\n\n'),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('完成'),
          ),
          if (_canReload)
            CupertinoDialogAction(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('重新读取日志'),
            ),
        ],
      ),
    );
    if (mounted && retry == true && _canReload) widget.onReload!();
  }

  String get _copyLabel => _copied ? '已复制' : '复制 ${_selected.length} 条';

  Future<void> _copy(List<DashboardLog> entries) async {
    final text = entries
        .where((entry) => _selected.contains(entry.id))
        .map((entry) => logText(entry, sample: _sample))
        .join('\n');
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted && _selecting) setState(() => _copied = true);
  }

  Future<void> _export(List<DashboardLog> entries) async {
    if (!_canExport) return;
    if (_sample) {
      await openChatDocument(
        context,
        '样例日志',
        [
          '时间范围：${_periods[_period]}',
          '级别：${_level ?? '全部级别'}',
          if (_search.text.trim().isNotEmpty) '搜索：${_search.text.trim()}',
          '',
          for (final entry in entries) logText(entry, sample: true),
        ].join('\n'),
      );
    } else if (widget.onExportArchive case final export?) {
      final startTime = _period == 0
          ? null
          : DateTime.now()
                    .subtract(Duration(minutes: _period))
                    .millisecondsSinceEpoch ~/
                1000;
      await export(startTime);
    }
  }

  void _openEntry(DashboardLog entry) {
    if (_selecting) {
      setState(() {
        if (!_selected.add(entry.id)) _selected.remove(entry.id);
        _copied = false;
      });
      return;
    }
    final trace = entry.traceId;
    final openTrace = widget.onOpenTrace;
    final message = logText(entry, sample: _sample);
    var copied = false;
    pushPreviewPage(
      context,
      title: '日志详情',
      builder: (context) => StatefulBuilder(
        builder: (context, setDetailState) => PreviewPage(
          title: '日志详情',
          sections: [
            PreviewSection(
              rows: [
                Padding(
                  padding: const EdgeInsets.all(PreviewStyle.pageInset),
                  child: SelectableRegion(
                    selectionControls: cupertinoTextSelectionHandleControls,
                    contextMenuBuilder: logSelectionMenu,
                    child: Text(
                      message,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontFamilyFallback: [
                          'Menlo',
                          'Consolas',
                          'CupertinoSystemText',
                        ],
                      ),
                    ),
                  ),
                ),
                PreviewRow(
                  label: copied ? '已复制' : '复制内容',
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: message));
                    if (context.mounted) setDetailState(() => copied = true);
                  },
                ),
                if (trace != null && openTrace != null)
                  PreviewRow(
                    label: '查看 Trace',
                    onTap: () => openTrace(context, trace),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
