// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import 'preview_style.dart';

Future<void> pushPreviewPage(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => Navigator.of(context).push<void>(
  _PreviewPageRoute(
    title: title,
    builder: builder,
    reduceMotion: MediaQuery.disableAnimationsOf(context),
  ),
);

class _PreviewPageRoute extends CupertinoPageRoute<void> {
  _PreviewPageRoute({
    required super.title,
    required super.builder,
    required this.reduceMotion,
  });

  final bool reduceMotion;

  @override
  Duration get transitionDuration => reduceMotion
      ? PreviewStyle.reducedTransitionDuration
      : PreviewStyle.transitionDuration;
}

class PreviewPage extends StatelessWidget {
  const PreviewPage({super.key, required this.title, required this.sections});

  final String title;
  final List<Widget> sections;

  @override
  Widget build(BuildContext context) {
    final chrome = PreviewChrome.of(context);
    final padding = MediaQuery.paddingOf(context);
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: Text(title),
            alwaysShowMiddle: false,
            backgroundColor: chrome.opaque
                ? CupertinoColors.systemGroupedBackground
                : null,
            enableBackgroundFilterBlur: !chrome.opaque,
            transitionBetweenRoutes: !MediaQuery.disableAnimationsOf(context),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              padding.left + PreviewStyle.pageInset,
              0,
              padding.right + PreviewStyle.pageInset,
              chrome.bottomInset + PreviewStyle.pageInset,
            ),
            sliver: SliverList.list(
              children: [
                for (final section in sections)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: PreviewStyle.sectionGap,
                    ),
                    child: section,
                  ),
              ],
            ),
          ),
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
    decoration: BoxDecoration(
      color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
        context,
      ),
      borderRadius: BorderRadius.circular(PreviewStyle.rowRadius),
    ),
    header: Semantics(header: true, child: Text(title)),
    children: rows,
  );
}

class PreviewRow extends StatelessWidget {
  const PreviewRow({
    super.key,
    required this.label,
    this.detail,
    this.value,
    this.leading,
    this.trailing,
    this.selected,
    this.onTap,
  });

  final String label;
  final String? detail;
  final String? value;
  final Widget? leading;
  final Widget? trailing;
  final bool? selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stackValue = MediaQuery.textScalerOf(context).scale(17) > 23;
    final reading = value;
    final description = [?detail, if (stackValue && reading != null) reading];
    final tile = CupertinoListTile.notched(
      leading: leading,
      title: Text(label, maxLines: 2),
      subtitle: description.isEmpty
          ? null
          : Text(description.join(' · '), maxLines: 4),
      additionalInfo: reading == null || stackValue
          ? null
          : Text(
              reading,
              style: TextStyle(
                color: CupertinoColors.label.resolveFrom(context),
                fontWeight: FontWeight.w600,
              ),
            ),
      trailing:
          trailing ??
          switch (selected) {
            true => const Icon(CupertinoIcons.checkmark, size: 18),
            false => const SizedBox(width: 18),
            null => onTap == null ? null : const CupertinoListTileChevron(),
          },
      onTap: onTap,
    );
    return selected == null ? tile : Semantics(selected: selected, child: tile);
  }
}

class PreviewStatusCard extends StatelessWidget {
  const PreviewStatusCard({
    super.key,
    required this.title,
    required this.status,
    required this.detail,
    required this.color,
  });

  final String title;
  final String status;
  final String detail;
  final CupertinoDynamicColor color;

  @override
  Widget build(BuildContext context) => PreviewSection(
    title: title,
    rows: [
      PreviewRow(
        label: status,
        detail: detail,
        leading: Icon(
          CupertinoIcons.circle_fill,
          size: 10,
          color: color.resolveFrom(context),
        ),
      ),
    ],
  );
}
