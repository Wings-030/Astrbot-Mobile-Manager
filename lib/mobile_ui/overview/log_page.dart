// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../../data/overview/log_repository.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import 'activity_metric.dart';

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
  final _scroll = ScrollController();
  late final AppLifecycleListener _lifecycle;
  String _query = '';
  String _level = '全部';
  int _period = 0;
  LogState? _paused;
  bool _routeVisible = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (_) => _reportVisibility(),
    );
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
    _lifecycle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _resume() {
    setState(() => _paused = null);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repository,
    builder: (context, _) {
      final live = widget.repository.state;
      final shown = live.entries.isEmpty ? live : _paused ?? live;
      final sample = live.connection == LogConnection.sample;
      final levels = <String>{
        '全部',
        if (!sample) 'TRACE',
        'DEBUG',
        'INFO',
        if (!sample) 'SUCCESS',
        'WARN',
        if (!sample) 'WARNING',
        'ERROR',
        if (!sample) 'CRITICAL',
        for (final entry in shown.entries) entry.level,
      };
      final periods = {
        0: '全部时间',
        5: '近 5 分钟',
        15: '近 15 分钟',
        if (!sample) ...{60: '近 1 小时', 1440: '近 24 小时'},
      };
      final begin = shown.now.subtract(Duration(minutes: _period));
      final query = _query.trim().toLowerCase();
      final entries = shown.entries
          .where(
            (entry) =>
                (_period == 0 || !entry.at.isBefore(begin)) &&
                (_level == '全部' || _level == entry.level) &&
                '${entry.source ?? ''} ${entry.message}'.toLowerCase().contains(
                  query,
                ),
          )
          .toList(growable: false);
      final status = switch (live.connection) {
        LogConnection.sample => '离线样例',
        LogConnection.stopped => '实时订阅已暂停',
        LogConnection.offline => '连接中断',
        LogConnection.connecting =>
          live.historyLoading ? '正在读取历史日志' : '正在连接实时日志',
        LogConnection.live => '正在接收实时日志',
        LogConnection.interrupted => '实时日志连接中断',
      };

      return NotificationListener<UserScrollNotification>(
        onNotification: (event) {
          if (!sample &&
              _paused == null &&
              event.depth == 0 &&
              event.metrics.axis == Axis.vertical &&
              event.direction == ScrollDirection.reverse) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _paused == null) setState(() => _paused = live);
            });
          }
          return false;
        },
        child: PreviewPage(
          title: '日志',
          controller: _scroll,
          trailing: sample
              ? null
              : CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.square(PreviewStyle.targetSize),
                  onPressed: _paused == null
                      ? () => setState(() => _paused = live)
                      : _resume,
                  child: Text(
                    _paused == null ? '暂停跟随' : '恢复跟随',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
          sections: [
            if (!sample)
              PreviewSection(
                rows: [
                  PreviewRow(label: status, detail: live.liveProblem?.message),
                  if (live.historyProblem case final problem?)
                    PreviewRow(label: '历史日志读取失败', detail: problem.message),
                  if (live.connection != LogConnection.offline &&
                      live.connection != LogConnection.connecting)
                    PreviewRow(label: '重新读取日志', onTap: widget.onReload),
                ],
              ),
            CupertinoSearchTextField(
              key: const ValueKey('log-search'),
              padding: const EdgeInsets.all(PreviewStyle.pageInset - 2),
              placeholder: '搜索日志',
              onChanged: (text) => setState(() => _query = text),
            ),
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '级别',
                  value: _level,
                  onTap: () async {
                    final level = await chatOptions(context, '日志级别', {
                      for (final level in levels) level: level,
                    });
                    if (level != null && mounted)
                      setState(() => _level = level);
                  },
                ),
                PreviewRow(
                  label: '时间范围',
                  value: periods[_period],
                  onTap: () async {
                    final period = await chatOptions(context, '时间范围', periods);
                    if (period != null && mounted)
                      setState(() => _period = period);
                  },
                ),
                if (widget.onAdvance case final advance?)
                  PreviewRow(
                    label: '推进 1 分钟',
                    detail: '查看下一批样例事件',
                    onTap: advance,
                  ),
                if (widget.onExportArchive case final export?)
                  PreviewRow(
                    label: widget.exporting ? '正在导出诊断包' : '导出诊断包',
                    detail: '按所选时段下载服务端脱敏 ZIP',
                    onTap:
                        widget.exporting ||
                            live.connection == LogConnection.offline
                        ? null
                        : () => export(
                            _period == 0
                                ? null
                                : DateTime.now()
                                          .subtract(Duration(minutes: _period))
                                          .millisecondsSinceEpoch ~/
                                      1000,
                          ),
                  )
                else if (sample)
                  PreviewRow(
                    label: '导出日志',
                    onTap: () => openChatDocument(
                      context,
                      '日志导出',
                      [
                        '时间范围：${periods[_period]}',
                        '级别：$_level',
                        if (query.isNotEmpty) '搜索：${_query.trim()}',
                        '',
                        for (final entry in entries)
                          '${_logTime(entry.at, sample: true)} [${entry.level}] ${entry.source} · ${entry.message}',
                      ].join('\n'),
                    ),
                  ),
              ],
            ),
            if (entries.isEmpty)
              PreviewSection(
                rows: [
                  PreviewRow(label: live.historyLoading ? '正在读取日志' : '没有匹配的日志'),
                ],
              )
            else
              Text('${entries.length} 条日志 · 最新在前'),
          ],
          listSliver: entries.isEmpty
              ? null
              : SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final description = [
                      _logTime(entry.at, sample: sample),
                      ?entry.source,
                    ].join(' · ');
                    return DecoratedBox(
                      decoration: PreviewStyle.cardDecoration(context),
                      child: PreviewRow(
                        label: entry.message,
                        detail: description,
                        value: entry.level,
                        valueStyle:
                            const {'ERROR', 'CRITICAL'}.contains(entry.level)
                            ? TextStyle(
                                color: CupertinoColors.systemRed.resolveFrom(
                                  context,
                                ),
                              )
                            : null,
                        onTap: () => _openDetail(context, entry, description),
                      ),
                    );
                  },
                ),
        ),
      );
    },
  );

  Future<void> _openDetail(
    BuildContext context,
    DashboardLog entry,
    String description,
  ) {
    final trace = entry.traceId;
    final openTrace = widget.onOpenTrace;
    final message = '$description\n[${entry.level}]\n\n${entry.message}';
    if (trace == null || openTrace == null) {
      return openChatDocument(context, '日志详情', message);
    }
    return pushPreviewPage(
      context,
      title: '日志详情',
      builder: (context) => PreviewPage(
        title: '日志详情',
        sections: [
          PreviewSection(
            rows: [
              Padding(padding: const EdgeInsets.all(16), child: Text(message)),
              PreviewRow(
                label: '查看 Trace',
                onTap: () => openTrace(context, trace),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _logTime(DateTime value, {required bool sample}) {
  final time = value.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  final seconds = two(time.second);
  if (sample) {
    return '${activityTime(value, date: true)} ${activityTime(value, date: false)}:$seconds';
  }
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:$seconds';
}
