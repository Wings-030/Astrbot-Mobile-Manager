// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_management.dart';

Future<ManagedItem?> editManagedItem(
  BuildContext context,
  DemoManagementStore store,
  ManagedKind kind, {
  ManagedItem? item,
  Map<String, Object?> defaults = const {},
}) => Navigator.of(context).push<ManagedItem>(
  CupertinoPageRoute(
    fullscreenDialog: true,
    title: item == null ? '新建${kind.item}' : '编辑${kind.item}',
    builder: (_) =>
        _ManagedForm(store: store, kind: kind, item: item, defaults: defaults),
  ),
);

class ManagedSwitch extends StatelessWidget {
  const ManagedSwitch({
    super.key,
    required this.label,
    this.detail,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? detail;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final toggle = change == null ? null : () => change(!value);
    return Semantics(
      container: true,
      label: label,
      enabled: change != null,
      toggled: value,
      onTap: toggle,
      child: ExcludeSemantics(
        child: PreviewRow(
          label: label,
          detail: detail,
          onTap: toggle,
          trailing: SizedBox(
            height: PreviewStyle.targetSize,
            child: CupertinoSwitch(value: value, onChanged: change),
          ),
        ),
      ),
    );
  }
}

class ManagedFeedback extends StatelessWidget {
  const ManagedFeedback(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(PreviewStyle.pageInset),
    child: Semantics(container: true, liveRegion: true, child: Text(text)),
  );
}

class _ManagedForm extends StatefulWidget {
  const _ManagedForm({
    required this.store,
    required this.kind,
    required this.item,
    required this.defaults,
  });

  final DemoManagementStore store;
  final ManagedKind kind;
  final ManagedItem? item;
  final Map<String, Object?> defaults;

  @override
  State<_ManagedForm> createState() => _ManagedFormState();
}

class _ManagedFormState extends State<_ManagedForm> {
  late final _fields = managedFields(widget.kind);
  late final _original = {
    ...managedDefaults(_fields),
    ...widget.defaults,
    ...?widget.item?.values,
  };
  late final Map<String, Object?> _draft = {..._original};
  bool _submitted = false;
  bool _confirming = false;
  String? _failure;

  Map<String, Object?> _normalized(
    List<ManagedField> fields,
    Map<String, Object?> source,
  ) => {
    for (final field in fields)
      field.key: switch (field.type) {
        ManagedFieldType.object => _normalized(
          field.fields,
          source[field.key]! as Map<String, Object?>,
        ),
        ManagedFieldType.number => num.tryParse(
          source[field.key]?.toString() ?? '',
        ),
        _ =>
          source[field.key] is String
              ? (source[field.key]! as String).trim()
              : source[field.key],
      },
  };

  bool get _dirty => jsonEncode(_draft) != jsonEncode(_original);

  void _change(String key, Object? value) => setState(() {
    _draft[key] = value;
    _failure = null;
  });

  void _save() {
    final validation = firstManagedError(_fields, _draft);
    setState(() {
      _submitted = true;
      _failure = validation;
    });
    if (validation != null) return;
    final store = widget.store;
    final item = widget.item;
    final values = {
      if (item != null && widget.kind == ManagedKind.profile)
        ...?store.item(item.id)?.values,
      ..._normalized(_fields, _draft),
    };
    final issue = store.formConflict(widget.kind, item?.id, values);
    if (issue != null) {
      setState(() => _failure = issue);
      return;
    }
    final saved = store.save(widget.kind, item?.id, values);
    if (saved == null) {
      setState(() => _failure = store.connected ? '这条记录已移除' : '连接中断，无法保存');
      return;
    }
    Navigator.of(context).pop(saved);
  }

  Future<void> _cancel() async {
    if (_confirming) return;
    if (_dirty) {
      _confirming = true;
      final discard = await showCupertinoDialog<bool>(
        context: context,
        builder: (context) => CupertinoAlertDialog(
          title: const Text('放弃未保存的修改？'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('继续编辑'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('放弃修改'),
            ),
          ],
        ),
      );
      _confirming = false;
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Iterable<Widget> _rows(
    List<ManagedField> fields,
    Map<String, Object?> values,
    void Function(String, Object?) change,
  ) sync* {
    for (final field in fields) {
      final value = values[field.key];
      final error = _submitted ? validateManagedField(field, value) : null;
      switch (field.type) {
        case ManagedFieldType.toggle:
          yield ManagedSwitch(
            label: field.label,
            value: value == true,
            onChanged: (value) => change(field.key, value),
          );
        case ManagedFieldType.choice:
          yield PreviewRow(
            label: field.label,
            value: value as String?,
            onTap: () async {
              final picked = await chatOptions(context, field.label, {
                for (final option in field.options) option: option,
              });
              if (picked != null && mounted) change(field.key, picked);
            },
          );
        case ManagedFieldType.reference:
          final store = widget.store;
          yield PreviewRow(
            label: field.label,
            detail: error,
            value: value is int ? store.item(value)?.name : '未选择',
            onTap: () async {
              final options = {
                if (!field.mandatory) 0: '清除选择',
                for (final entry in store.items(field.reference!))
                  entry.id: entry.name,
              };
              if (options.isEmpty) {
                setState(() => _failure = '请先新建${field.reference!.item}');
                return;
              }
              final picked = await chatOptions(context, field.label, options);
              if (picked != null && mounted) {
                change(field.key, picked == 0 ? null : picked);
              }
            },
          );
        case ManagedFieldType.list:
          final entries = (value! as List).cast<String>();
          yield PreviewRow(
            label: field.label,
            value: '${entries.length} 项',
            onTap: () async {
              final option = await chatOptions(context, field.label, {
                -1: '添加一项',
                for (final (index, entry) in entries.indexed)
                  index: '编辑 $entry',
              });
              if (option == null || !mounted) return;
              if (option == -1) {
                final text = await chatText(context, '添加${field.label}');
                if (text != null && mounted) {
                  change(field.key, [...entries, text]);
                }
                return;
              }
              final action = await chatOptions(context, entries[option], {
                true: '修改内容',
                false: '移除',
              });
              if (action == null || !mounted) return;
              final edited = [...entries];
              if (action) {
                final text = await chatText(
                  context,
                  '编辑${field.label}',
                  initial: entries[option],
                );
                if (text == null || !mounted) return;
                edited[option] = text;
              } else {
                edited.removeAt(option);
              }
              change(field.key, edited);
            },
          );
          if (entries.isNotEmpty) yield ManagedFeedback(entries.join('、'));
        case ManagedFieldType.object:
          break;
        case ManagedFieldType.text:
        case ManagedFieldType.paragraph:
        case ManagedFieldType.number:
          yield _ManagedInput(
            key: ValueKey('managed-field-${field.key}'),
            field: field,
            initial: value?.toString() ?? '',
            error: error,
            onChanged: (value) => change(field.key, value),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<ManagedItem>(
    canPop: !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _cancel();
    },
    child: PreviewPage(
      title: widget.item == null
          ? '新建${widget.kind.item}'
          : '编辑${widget.kind.item}',
      leading: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _cancel,
        child: const Text('取消'),
      ),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _save,
        child: const Text('保存'),
      ),
      sections: [
        if (_dirty) const ManagedFeedback('有未保存的修改'),
        if (_failure != null) ManagedFeedback(_failure!),
        PreviewSection(rows: _rows(_fields, _draft, _change).toList()),
        for (final object in _fields.where(
          (field) => field.type == ManagedFieldType.object,
        ))
          PreviewSection(
            title: object.label,
            rows: _rows(
              object.fields,
              _draft[object.key]! as Map<String, Object?>,
              (key, value) {
                _change(object.key, {
                  ..._draft[object.key]! as Map<String, Object?>,
                  key: value,
                });
              },
            ).toList(),
          ),
      ],
    ),
  );
}

class _ManagedInput extends StatefulWidget {
  const _ManagedInput({
    super.key,
    required this.field,
    required this.initial,
    required this.error,
    required this.onChanged,
  });

  final ManagedField field;
  final String initial;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  State<_ManagedInput> createState() => _ManagedInputState();
}

class _ManagedInputState extends State<_ManagedInput> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final multiline = field.type == ManagedFieldType.paragraph;
    return Padding(
      padding: const EdgeInsets.all(PreviewStyle.pageInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(field.mandatory ? '${field.label}（必填）' : field.label),
          const SizedBox(height: 8),
          Semantics(
            label: field.label,
            child: CupertinoTextField(
              controller: _controller,
              padding: const EdgeInsets.all(12),
              minLines: multiline ? 3 : 1,
              maxLines: multiline ? 6 : 1,
              keyboardType: field.type == ManagedFieldType.number
                  ? const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    )
                  : multiline
                  ? TextInputType.multiline
                  : TextInputType.text,
              onChanged: widget.onChanged,
            ),
          ),
          if (widget.error != null) ...[
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(
                widget.error!,
                style: const TextStyle(color: CupertinoColors.systemRed),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
