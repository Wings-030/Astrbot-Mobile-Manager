// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';

class ChatIconButton extends StatelessWidget {
  const ChatIconButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.square(PreviewStyle.targetSize),
      onPressed: onPressed,
      child: Icon(icon, size: 22),
    ),
  );
}

Future<T?> chatOptions<T extends Object>(
  BuildContext context,
  String title,
  Map<T, String> choices,
) => showCupertinoModalPopup<T>(
  context: context,
  semanticsDismissible: true,
  builder: (context) => CupertinoActionSheet(
    title: Text(title),
    actions: [
      for (final option in choices.entries)
        CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(option.key),
          child: Text(option.value),
        ),
    ],
    cancelButton: CupertinoActionSheetAction(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('取消'),
    ),
  ),
);

Future<bool> confirmChatDelete(
  BuildContext context,
  String title,
  String message, {
  String confirmLabel = '删除',
}) async =>
    await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;

Future<String?> chatText(
  BuildContext context,
  String title, {
  String initial = '',
}) => showCupertinoDialog<String>(
  context: context,
  builder: (_) => _ChatTextDialog(title: title, initial: initial),
);

class _ChatTextDialog extends StatefulWidget {
  const _ChatTextDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_ChatTextDialog> createState() => _ChatTextDialogState();
}

class _ChatTextDialogState extends State<_ChatTextDialog> {
  late final _input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _input.text.trim();
    if (value.isNotEmpty) Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => CupertinoAlertDialog(
    title: Text(widget.title),
    content: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: CupertinoTextField(
        autofocus: true,
        controller: _input,
        maxLines: 3,
        minLines: 1,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      CupertinoDialogAction(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      CupertinoDialogAction(
        onPressed: _input.text.trim().isEmpty ? null : _submit,
        child: const Text('保存'),
      ),
    ],
  );
}

Future<void> openChatDocument(
  BuildContext context,
  String title,
  String text,
) => pushPreviewPage(
  context,
  title: title,
  builder: (_) => _ChatDocumentPage(title: title, text: text),
);

class _ChatDocumentPage extends StatefulWidget {
  const _ChatDocumentPage({required this.title, required this.text});

  final String title;
  final String text;

  @override
  State<_ChatDocumentPage> createState() => _ChatDocumentPageState();
}

class _ChatDocumentPageState extends State<_ChatDocumentPage> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    sections: [
      PreviewSection(
        rows: [
          Padding(
            padding: const EdgeInsets.all(PreviewStyle.pageInset),
            child: Text(widget.text),
          ),
          PreviewRow(
            label: _copied ? '已复制' : '复制内容',
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: widget.text));
              if (mounted) setState(() => _copied = true);
            },
          ),
        ],
      ),
    ],
  );
}
