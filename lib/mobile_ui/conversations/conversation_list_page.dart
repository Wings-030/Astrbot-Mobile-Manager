// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import 'chat_controls.dart';

class ConversationListPage extends StatelessWidget {
  const ConversationListPage({
    super.key,
    required this.title,
    required this.onSearch,
    required this.sections,
    this.searchPlaceholder = '搜索会话',
    this.onCreate,
    this.showCreate = true,
  });

  final String title;
  final String searchPlaceholder;
  final ValueChanged<String> onSearch;
  final VoidCallback? onCreate;
  final bool showCreate;
  final List<Widget> sections;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: title,
    trailing: showCreate
        ? ChatIconButton(
            label: '新建会话',
            icon: CupertinoIcons.square_pencil,
            onPressed: onCreate,
          )
        : null,
    sections: [
      CupertinoSearchTextField(
        placeholder: searchPlaceholder,
        onChanged: onSearch,
      ),
      ...sections,
    ],
  );
}
