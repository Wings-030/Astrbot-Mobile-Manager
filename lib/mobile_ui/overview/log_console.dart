// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderSliverList, SliverMultiBoxAdaptorParentData;

import '../../data/overview/log_repository.dart';
import '../components/preview_style.dart';
import 'activity_metric.dart';

class LogConsole extends StatefulWidget {
  const LogConsole({
    super.key,
    required this.entries,
    required this.sample,
    required this.following,
    required this.wrap,
    required this.fontSize,
    required this.theme,
    required this.selecting,
    required this.selected,
    required this.filter,
    required this.emptyMessage,
    required this.onBrowse,
    required this.onEntry,
  });

  final List<DashboardLog> entries;
  final bool sample;
  final bool following;
  final bool wrap;
  final double fontSize;
  final PreviewTheme theme;
  final bool selecting;
  final Set<int> selected;
  final Object filter;
  final String emptyMessage;
  final VoidCallback onBrowse;
  final ValueChanged<DashboardLog> onEntry;

  @override
  State<LogConsole> createState() => LogConsoleState();
}

class LogConsoleState extends State<LogConsole> {
  final _viewport = GlobalKey();
  final _older = GlobalKey();
  final _newer = GlobalKey();
  final _horizontal = ScrollController();
  ScrollController _vertical = ScrollController(keepScrollOffset: false);
  int _viewportGeneration = 0;
  int? _anchor;
  double _lineWidth = 0;
  double _pendingWidth = 0;
  final _widths = <int, double>{};
  TextScaler? _scaler;
  TextDirection? _direction;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    if (scaler != _scaler || direction != _direction) _resetWidths();
    _scaler = scaler;
    _direction = direction;
  }

  @override
  void didUpdateWidget(LogConsole oldWidget) {
    super.didUpdateWidget(oldWidget);
    final layoutChanged =
        oldWidget.fontSize != widget.fontSize || oldWidget.wrap != widget.wrap;
    final newEntries = !identical(oldWidget.entries, widget.entries);
    if (layoutChanged || widget.filter != oldWidget.filter) _resetWidths();

    if (widget.following) {
      if (!oldWidget.following) _replaceViewport(null, 0);
      return;
    }
    if (newEntries || layoutChanged) {
      final anchor = _visibleAnchor(oldWidget.entries);
      _replaceViewport(anchor?.entry, anchor?.offset ?? 0);
    }
  }

  // Recenter the two slivers on a surviving visible row. Its position stays
  // stable without measuring the variable-height rows between it and the end.
  ({int entry, double offset})? _visibleAnchor(List<DashboardLog> prior) {
    final viewport = _viewport.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || !viewport.hasSize) return null;
    final top = viewport.localToGlobal(Offset.zero).dy;
    final bottom = top + viewport.size.height;
    final anchor = _anchorIndex(prior);
    final remaining = {for (final entry in widget.entries) entry.id};
    ({int entry, double offset})? nearest;
    var closest = double.infinity;
    for (final (key, newer) in [(_older, false), (_newer, true)]) {
      final sliver =
          key.currentContext?.findRenderObject() as RenderSliverList?;
      for (
        var child = sliver?.firstChild;
        child != null;
        child = sliver!.childAfter(child)
      ) {
        final index =
            (child.parentData! as SliverMultiBoxAdaptorParentData).index!;
        final entry = prior[newer ? anchor + 1 + index : anchor - index].id;
        if (!remaining.contains(entry) || !child.hasSize) continue;
        final start = child.localToGlobal(Offset.zero).dy;
        final end = start + child.size.height;
        if (end <= top || start >= bottom) continue;
        final offset = end - bottom;
        // Prefer a complete bottom edge, but keep a partially visible stack
        // when it fills the viewport by itself.
        final distance = offset <= 0 ? -offset : viewport.size.height + offset;
        if (distance < closest) {
          closest = distance;
          nearest = (entry: entry, offset: offset);
        }
      }
    }
    return nearest;
  }

  int _anchorIndex(List<DashboardLog> entries) {
    if (_anchor case final anchor?) {
      final index = entries.indexWhere((entry) => entry.id == anchor);
      if (index >= 0) return index;
    }
    return entries.length - 1;
  }

  void _replaceViewport(int? anchor, double offset) {
    _anchor = anchor;
    final old = _vertical;
    _vertical = ScrollController(
      initialScrollOffset: offset,
      keepScrollOffset: false,
    );
    _viewportGeneration++;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void jumpToBottom() {
    if (_anchor != null) {
      setState(() => _replaceViewport(null, 0));
      return;
    }
    if (_vertical.hasClients) {
      _vertical.jumpTo(0);
    }
  }

  void _resetWidths() {
    _widths.clear();
    _lineWidth = 0;
  }

  void _measure(int entry, InlineSpan text) {
    var width = _widths[entry];
    if (width == null) {
      final painter = TextPainter(
        text: text,
        textDirection: _direction,
        textScaler: _scaler!,
      )..layout();
      width = painter.width.ceilToDouble() + 24;
      painter.dispose();
      if (_widths.length >= 512) _widths.remove(_widths.keys.first);
      _widths[entry] = width;
    }
    if (width <= math.max(_lineWidth, _pendingWidth)) return;
    if (_pendingWidth == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.wrap) setState(() => _lineWidth = _pendingWidth);
        _pendingWidth = 0;
      });
    }
    _pendingWidth = width;
  }

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        (widget.theme.brightness ?? CupertinoTheme.brightnessOf(context)) ==
        Brightness.dark;
    final background = dark ? const Color(0xff151719) : const Color(0xfffbfbfd);
    final muted = dark ? const Color(0xffabb3bf) : const Color(0xff495568);
    final anchor = _anchorIndex(widget.entries);
    final list = NotificationListener<ScrollUpdateNotification>(
      onNotification: (event) {
        if (widget.following &&
            event.depth == 0 &&
            event.metrics.axis == Axis.vertical &&
            event.metrics.pixels > 0 &&
            (event.scrollDelta ?? 0) > 0) {
          widget.onBrowse();
        }
        return false;
      },
      child: CustomScrollView(
        key: ValueKey(('console-scroll', _viewportGeneration)),
        controller: _vertical,
        primary: false,
        reverse: true,
        center: _older,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (anchor < widget.entries.length - 1)
            SliverList.builder(
              key: _newer,
              itemCount: widget.entries.length - anchor - 1,
              itemBuilder: (context, index) =>
                  _row(widget.entries[anchor + 1 + index], dark, muted),
            ),
          SliverList.builder(
            key: _older,
            itemCount: anchor + 1,
            itemBuilder: (context, index) =>
                _row(widget.entries[anchor - index], dark, muted),
          ),
        ],
      ),
    );
    Widget body = widget.wrap
        ? list
        : LayoutBuilder(
            builder: (context, constraints) => CupertinoScrollbar(
              controller: _horizontal,
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: math.max(constraints.maxWidth, _lineWidth),
                  child: list,
                ),
              ),
            ),
          );
    body = CupertinoScrollbar(
      controller: _vertical,
      notificationPredicate: (event) =>
          event.metrics.axis == Axis.vertical &&
          event.depth == (widget.wrap ? 0 : 1),
      child: body,
    );
    body = SelectableRegion(
      selectionControls: cupertinoTextSelectionHandleControls,
      contextMenuBuilder: logSelectionMenu,
      onSelectionChanged: (selection) {
        if (selection != null && selection.plainText.isNotEmpty) {
          widget.onBrowse();
        }
      },
      child: body,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(PreviewStyle.rowRadius),
        border: Border.all(color: muted.withValues(alpha: 0.24)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(PreviewStyle.rowRadius),
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SizedBox.expand(
                  key: _viewport,
                  child: widget.entries.isEmpty
                      ? Center(
                          child: Text(
                            widget.emptyMessage,
                            style: TextStyle(color: muted),
                          ),
                        )
                      : body,
                ),
              ),
              if (constraints.maxHeight >
                  MediaQuery.textScalerOf(context).scale(24) + 30)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: Text(
                    '${widget.entries.length} 条日志 · ${widget.following ? '自动跟随' : '已暂停跟随'}',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(DashboardLog entry, bool dark, Color muted) {
    final selected = widget.selected.contains(entry.id);
    final color = _levelColor(entry.level, dark);
    final text = TextSpan(
      style: TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Menlo', 'Consolas', 'CupertinoSystemText'],
        fontSize: widget.fontSize,
        height: 1.38,
        color: color,
      ),
      children: [
        TextSpan(
          text: '${_logTime(entry.at, sample: widget.sample)} ',
          style: TextStyle(color: muted),
        ),
        TextSpan(
          text: '[${entry.level}] ',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (entry.source case final source?) TextSpan(text: '$source · '),
        TextSpan(text: entry.message),
      ],
    );
    if (!widget.wrap) _measure(entry.id, text);
    final line = Text.rich(
      text,
      softWrap: widget.wrap,
      overflow: TextOverflow.visible,
    );
    return Semantics(
      key: ValueKey(entry.id),
      button: true,
      selected: widget.selecting ? selected : null,
      onTapHint: widget.selecting ? '切换日志选择' : '打开日志详情',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onEntry(entry),
        child: ColoredBox(
          color: selected
              ? color.withValues(alpha: 0.17)
              : const Color(0x00000000),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: widget.selecting
                ? SelectionContainer.disabled(child: line)
                : line,
          ),
        ),
      ),
    );
  }
}

Widget logSelectionMenu(BuildContext context, SelectableRegionState state) =>
    CupertinoAdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: state.contextMenuButtonItems,
    );

String logText(DashboardLog entry, {required bool sample}) =>
    '${_logTime(entry.at, sample: sample)} [${entry.level}] '
    '${entry.source == null ? '' : '${entry.source} · '}${entry.message}';

String _logTime(DateTime value, {required bool sample}) {
  final time = value.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  if (sample) {
    return '${activityTime(value, date: true)} ${activityTime(value, date: false)}:${two(time.second)}';
  }
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

Color _levelColor(String level, bool dark) => switch (level) {
  'ERROR' ||
  'CRITICAL' ||
  'FATAL' => dark ? const Color(0xffff8f99) : const Color(0xffa32737),
  'WARN' ||
  'WARNING' => dark ? const Color(0xffecd579) : const Color(0xff785507),
  'SUCCESS' => dark ? const Color(0xff84df9c) : const Color(0xff206b3b),
  'TRACE' ||
  'DEBUG' => dark ? const Color(0xffb4b5d6) : const Color(0xff554979),
  _ => dark ? const Color(0xff85dce7) : const Color(0xff225766),
};
