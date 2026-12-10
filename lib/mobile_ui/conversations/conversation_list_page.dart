// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_protocol.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import 'chat_controls.dart';

typedef ConversationListItem<T> = ({
  Object id,
  T value,
  String title,
  String? detail,
});

class ConversationListPage<T> extends StatefulWidget {
  const ConversationListPage({
    super.key,
    required this.title,
    required this.items,
    required this.onSearch,
    required this.onOpen,
    required this.onDelete,
    this.sections = const [],
    this.afterList,
    this.listTitle,
    this.emptyLabel = '暂无会话',
    this.searchPlaceholder = '搜索会话',
    this.searchOnSubmit = false,
    this.onCreate,
    this.onRefresh,
    this.onExport,
    this.showCreate = true,
    this.canManage = true,
    this.busy = false,
    this.selectionScope,
    this.selectionPage = 1,
  });

  final String title;
  final List<ConversationListItem<T>>? items;
  final List<Widget> sections;
  final Widget? afterList;
  final String? listTitle;
  final String emptyLabel;
  final String searchPlaceholder;
  final bool searchOnSubmit;
  final ValueChanged<String> onSearch;
  final ValueChanged<T>? onOpen;
  final Future<int> Function(List<T>) onDelete;
  final Future<void> Function(List<T>)? onExport;
  final VoidCallback? onCreate;
  final Future<void> Function()? onRefresh;
  final bool showCreate;
  final bool canManage;
  final bool busy;
  final Object? selectionScope;
  final int selectionPage;

  @override
  State<ConversationListPage<T>> createState() =>
      _ConversationListPageState<T>();
}

class _ConversationListPageState<T> extends State<ConversationListPage<T>> {
  final _selected = <Object, ({T value, int page})>{};
  bool _editing = false;
  bool _working = false;

  bool get _busy => _working || widget.busy;
  bool get _canManage => widget.canManage && !_busy;
  List<ConversationListItem<T>> get _items => widget.items ?? [];

  @override
  void didUpdateWidget(covariant ConversationListPage<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectionScope != widget.selectionScope) _selected.clear();
    if (widget.items == null) return;
    final visible = {for (final row in _items) row.id: row.value};
    _selected.removeWhere(
      (id, selection) =>
          selection.page == widget.selectionPage && !visible.containsKey(id),
    );
    for (final row in _items) {
      if (_selected.containsKey(row.id)) {
        _selected[row.id] = (value: row.value, page: widget.selectionPage);
      }
    }
  }

  void _setEditing(bool editing) {
    FocusScope.of(context).unfocus();
    setState(() {
      _editing = editing;
      _selected.clear();
    });
  }

  void _select(ConversationListItem<T> item) {
    if (!_canManage) return;
    setState(() {
      if (_selected.remove(item.id) == null) {
        _selected[item.id] = (value: item.value, page: widget.selectionPage);
      }
    });
  }

  void _selectAll(bool clear) {
    setState(() {
      for (final item in _items) {
        if (clear) {
          _selected.remove(item.id);
        } else {
          _selected[item.id] = (value: item.value, page: widget.selectionPage);
        }
      }
    });
  }

  List<T> get _selection => [for (final entry in _selected.values) entry.value];

  Future<void> _delete(List<T> items, {String? title}) async {
    if (items.isEmpty || !_canManage) return;
    final scope = widget.selectionScope;
    final remove = widget.onDelete;
    await _run(() async {
      final confirmed = await confirmChatDelete(
        context,
        title == null ? '删除选中会话？' : '删除会话？',
        title == null ? '将删除 ${items.length} 项会话及其记录。' : '将删除「$title」及其记录。',
      );
      if (!confirmed ||
          !mounted ||
          !widget.canManage ||
          widget.selectionScope != scope) {
        return;
      }
      final failed = await remove(items);
      if (!mounted || widget.selectionScope != scope) return;
      if (_editing) _setEditing(false);
      if (failed > 0 && mounted) {
        await dashboardMessage(context, '$failed 项会话未删除，请查看刷新后的列表。');
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _working = true);
    try {
      await action();
    } on AstrBotApiException catch (error) {
      if (mounted && error.problem == AstrBotApiProblem.resultUnknown) {
        _setEditing(false);
        await widget.onRefresh?.call();
      }
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _menu(ConversationListItem<T> row) async {
    if (!_canManage || _editing) return;
    final scope = widget.selectionScope;
    final choice = await showCupertinoModalPopup<bool>(
      context: context,
      semanticsDismissible: true,
      builder: (context) => CupertinoActionSheet(
        title: Text(row.title),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('打开会话'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除会话'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ),
    );
    if (!mounted || !_canManage || widget.selectionScope != scope) return;
    if (choice == true) await _delete([row.value], title: row.title);
    if (choice == false) widget.onOpen?.call(row.value);
  }

  Widget _row(ConversationListItem<T> item) {
    final selected = _selected.containsKey(item.id);
    final swipe = !_editing && _canManage;
    return Dismissible(
      key: ValueKey(item.id),
      direction: swipe ? DismissDirection.endToStart : DismissDirection.none,
      background: ColoredBox(
        color: CupertinoColors.systemRed.resolveFrom(context),
        child: const Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: 20),
            child: Icon(CupertinoIcons.trash, color: CupertinoColors.white),
          ),
        ),
      ),
      confirmDismiss: (_) async {
        await _delete([item.value], title: item.title);
        return false; // The refreshed data owns row removal.
      },
      child: ColoredBox(
        color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
          context,
        ),
        child: GestureDetector(
          onLongPress: swipe ? () => _menu(item) : null,
          child: PreviewRow(
            label: item.title,
            detail: item.detail,
            selected: _editing ? selected : null,
            leading: _editing
                ? Icon(
                    selected
                        ? CupertinoIcons.check_mark_circled_solid
                        : CupertinoIcons.circle,
                    color: selected
                        ? CupertinoTheme.of(context).primaryColor
                        : CupertinoColors.secondaryLabel.resolveFrom(context),
                    size: 22,
                  )
                : null,
            trailing: _editing ? const SizedBox.shrink() : null,
            onTap: _editing
                ? (_canManage ? () => _select(item) : null)
                : (_busy || widget.onOpen == null
                      ? null
                      : () => widget.onOpen?.call(item.value)),
          ),
        ),
      ),
    );
  }

  Widget _navButton(String label, VoidCallback? onPressed) => CupertinoButton(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    minimumSize: Size.square(PreviewStyle.targetSize),
    onPressed: onPressed,
    child: Text(label, maxLines: 1),
  );

  @override
  Widget build(BuildContext context) {
    final allSelected =
        _items.isNotEmpty &&
        _items.every((row) => _selected.containsKey(row.id));
    final searchEnabled = !_busy;
    final export = widget.onExport;
    final refresh = widget.onRefresh;
    return PreviewPage(
      title: widget.title,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_editing) ...[
            _navButton(
              allSelected ? '取消全选' : '全选',
              _canManage && _items.isNotEmpty
                  ? () => _selectAll(allSelected)
                  : null,
            ),
            _navButton('完成', _busy ? null : () => _setEditing(false)),
          ] else ...[
            _navButton(
              '编辑',
              _canManage && _items.isNotEmpty ? () => _setEditing(true) : null,
            ),
            if (widget.showCreate)
              ChatIconButton(
                label: '新建会话',
                icon: CupertinoIcons.square_pencil,
                onPressed: _busy ? null : widget.onCreate,
              ),
          ],
        ],
      ),
      onRefresh: refresh == null
          ? null
          : () async {
              if (!_busy) await refresh();
            },
      bottomBar: _editing
          ? DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: CupertinoColors.separator.resolveFrom(context),
                    width: 0.5,
                  ),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '已选 ${_selected.length} 项',
                          style: CupertinoTheme.of(context).textTheme.textStyle,
                        ),
                      ),
                      if (export != null)
                        _navButton(
                          '导出所选',
                          _canManage && _selected.isNotEmpty
                              ? () => _run(() => export(_selection))
                              : null,
                        ),
                      CupertinoButton(
                        minimumSize: Size.square(PreviewStyle.targetSize),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        onPressed: _canManage && _selected.isNotEmpty
                            ? () => _delete(_selection)
                            : null,
                        child: Text(
                          '删除所选',
                          style: TextStyle(
                            color:
                                (_canManage && _selected.isNotEmpty
                                        ? CupertinoColors.systemRed
                                        : CupertinoColors.secondaryLabel)
                                    .resolveFrom(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
      sections: [
        CupertinoSearchTextField(
          key: const ValueKey('conversation-search'),
          placeholder: widget.searchPlaceholder,
          enabled: searchEnabled,
          onChanged: widget.searchOnSubmit
              ? (value) {
                  if (value.isEmpty) widget.onSearch(value);
                }
              : widget.onSearch,
          onSubmitted: widget.searchOnSubmit ? widget.onSearch : null,
        ),
        for (final section in widget.sections)
          IgnorePointer(key: section.key, ignoring: _working, child: section),
        if (widget.items != null)
          PreviewSection(
            key: const ValueKey('conversation-items'),
            title: widget.listTitle,
            rows: [
              if (_items.isEmpty) PreviewRow(label: widget.emptyLabel),
              for (final item in _items) _row(item),
            ],
          ),
        if (widget.afterList case final section?)
          IgnorePointer(key: section.key, ignoring: _working, child: section),
      ],
    );
  }
}

/// Keeps the last successful list during a refresh or transient failure.
class ConversationListRead<T> {
  T? data;
  Object? error;
  Future<void>? _pending;
  int _generation = 0;

  bool get loading => _pending != null;

  void invalidate({bool clear = false}) {
    _generation++;
    _pending = null;
    error = null;
    if (clear) data = null;
  }

  Future<void> refresh(Future<T> Function() load, VoidCallback onChanged) {
    if (_pending case final pending?) return pending;
    final generation = _generation;
    final read = Future<void>.microtask(() async {
      if (generation != _generation) return;
      try {
        final result = await load();
        if (generation == _generation) data = result;
      } catch (failure) {
        if (generation == _generation) error = failure;
      } finally {
        if (generation == _generation) {
          _pending = null;
          onChanged();
        }
      }
    });
    _pending = read;
    error = null;
    return read;
  }
}
