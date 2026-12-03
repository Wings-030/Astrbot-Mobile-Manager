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
            const CupertinoListTile.notched(title: Text('暂无会话'))
          else
            for (final session in sessions)
              CupertinoListTile.notched(title: Text(session)),
        ],
      ),
    ],
  );
}
