// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../management/managed_form.dart';

class SettingsField {
  const SettingsField(
    this.key,
    this.label, {
    this.initial = '',
    this.secret = false,
    this.numeric = false,
    this.toggle = false,
    this.options = const [],
  });

  final String key;
  final String label;
  final String initial;
  final bool secret;
  final bool numeric;
  final bool toggle;
  final List<String> options;
}

Future<bool> openSettingsForm(
  BuildContext context, {
  required String title,
  required List<SettingsField> fields,
  required String? Function(Map<String, String>) submit,
  String? detail,
  String action = '保存',
  bool confirmChanges = false,
}) async =>
    await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        fullscreenDialog: true,
        title: title,
        builder: (_) => _SettingsForm(
          title: title,
          fields: fields,
          submit: submit,
          detail: detail,
          action: action,
          confirmChanges: confirmChanges,
        ),
      ),
    ) ??
    false;

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({
    required this.title,
    required this.fields,
    required this.submit,
    required this.detail,
    required this.action,
    required this.confirmChanges,
  });

  final String title;
  final List<SettingsField> fields;
  final String? Function(Map<String, String>) submit;
  final String? detail;
  final String action;
  final bool confirmChanges;

  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late final _values = {
    for (final field in widget.fields) field.key: field.initial,
  };
  late final _controllers = {
    for (final field in widget.fields)
      if (field.options.isEmpty && !field.toggle)
        field.key: TextEditingController(text: field.initial),
  };
  String? _error;
  bool _confirming = false;

  bool get _dirty =>
      widget.fields.any((field) => _values[field.key] != field.initial);

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _change(String key, String value) => setState(() {
    _values[key] = value;
    _error = null;
  });

  void _submit() {
    final error = widget.submit(Map.unmodifiable(_values));
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = error);
    }
  }

  Future<void> _cancel() async {
    if (_confirming) return;
    if (widget.confirmChanges && _dirty) {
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
              onPressed: () => Navigator.pop(context, true),
              isDestructiveAction: true,
              child: const Text('放弃修改'),
            ),
          ],
        ),
      );
      _confirming = false;
      if (!mounted || discard != true) return;
    }
    Navigator.of(context).pop(false);
  }

  Widget _field(SettingsField field) {
    final value = _values[field.key]!;
    if (field.toggle) {
      return ManagedSwitch(
        label: field.label,
        value: value == 'true',
        onChanged: (value) => _change(field.key, value.toString()),
      );
    }
    if (field.options.isNotEmpty) {
      return PreviewRow(
        label: field.label,
        value: value,
        onTap: () async {
          final choice = await chatOptions(context, field.label, {
            for (final option in field.options) option: option,
          });
          if (choice != null && mounted) _change(field.key, choice);
        },
      );
    }
    return Padding(
      padding: const EdgeInsets.all(PreviewStyle.pageInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(field.label),
          const SizedBox(height: 8),
          Semantics(
            label: field.label,
            child: CupertinoTextField(
              key: ValueKey('settings-field-${field.key}'),
              controller: _controllers[field.key],
              obscureText: field.secret,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: field.numeric
                  ? TextInputType.number
                  : TextInputType.text,
              padding: const EdgeInsets.all(12),
              onChanged: (value) => _change(field.key, value),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !widget.confirmChanges || !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _cancel();
    },
    child: PreviewPage(
      title: widget.title,
      leading: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _cancel,
        child: const Text('取消'),
      ),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _submit,
        child: Text(widget.action),
      ),
      sections: [
        if (widget.detail != null) ManagedFeedback(widget.detail!),
        if (_error != null) ManagedFeedback(_error!),
        PreviewSection(
          rows: [for (final field in widget.fields) _field(field)],
        ),
      ],
    ),
  );
}
