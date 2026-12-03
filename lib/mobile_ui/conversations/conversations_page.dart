// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';

class ConversationsPage extends StatelessWidget {
  const ConversationsPage({super.key, required this.sessions});

  final List<String> sessions;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '会话',
    sections: [
      PreviewSection(
        title: '最近会话',
        rows: [
          if (sessions.isEmpty)
            const PreviewRow(label: '暂无会话')
          else
            for (final session in sessions)
              PreviewRow(
                label: session,
                onTap: () => pushPreviewPage(
                  context,
                  title: session,
                  builder: (_) => _ConversationPreview(title: session),
                ),
              ),
        ],
      ),
    ],
  );
}

class _ConversationPreview extends StatefulWidget {
  const _ConversationPreview({required this.title});

  final String title;

  @override
  State<_ConversationPreview> createState() => _ConversationPreviewState();
}

class _ConversationPreviewState extends State<_ConversationPreview> {
  final _draft = TextEditingController();

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    sections: [
      PreviewSection(
        title: '草稿',
        rows: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Semantics(
              label: '草稿',
              child: CupertinoTextField(
                controller: _draft,
                placeholder: '输入草稿',
                minLines: 2,
                maxLines: 4,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
