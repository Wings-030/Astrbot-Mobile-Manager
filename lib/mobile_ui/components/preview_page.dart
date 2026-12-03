// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

class PreviewPage extends StatelessWidget {
  const PreviewPage({super.key, required this.title, required this.sections});

  final String title;
  final List<Widget> sections;

  @override
  Widget build(BuildContext context) {
    final theme = CupertinoTheme.of(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.navLargeTitleTextStyle),
          ),
          for (final section in sections)
            Padding(padding: const EdgeInsets.only(top: 20), child: section),
        ],
      ),
    );
  }
}

class PreviewSection extends StatelessWidget {
  const PreviewSection({super.key, required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => CupertinoListSection.insetGrouped(
    margin: EdgeInsets.zero,
    header: Semantics(header: true, child: Text(title)),
    children: rows,
  );
}
