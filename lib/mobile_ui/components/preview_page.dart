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
  const PreviewPage({
    super.key,
    required this.title,
    required this.sections,
    this.leading,
    this.trailing,
    this.controller,
    this.listSliver,
    this.onRefresh,
    this.bottomBar,
  });

  final String title;
  final List<Widget> sections;
  final Widget? leading;
  final Widget? trailing;
  final ScrollController? controller;
  final Widget? listSliver;
  final Future<void> Function()? onRefresh;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final chrome = PreviewChrome.of(context);
    final padding = MediaQuery.paddingOf(context);
    final bottomInset = bottomBar == null ? chrome.bottomInset : 0.0;
    final scroll = CustomScrollView(
      controller: controller,
      physics: onRefresh == null
          ? null
          : const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
      slivers: [
        CupertinoSliverNavigationBar(
          largeTitle: Text(title),
          alwaysShowMiddle: false,
          leading: leading,
          automaticallyImplyLeading: leading == null,
          trailing: trailing,
          backgroundColor: chrome.opaque
              ? CupertinoColors.systemGroupedBackground
              : null,
          enableBackgroundFilterBlur: !chrome.opaque,
          transitionBetweenRoutes: !MediaQuery.disableAnimationsOf(context),
        ),
        if (onRefresh case final refresh?)
          CupertinoSliverRefreshControl(onRefresh: refresh),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            padding.left + PreviewStyle.pageInset,
            0,
            padding.right + PreviewStyle.pageInset,
            listSliver == null ? bottomInset + PreviewStyle.pageInset : 0,
          ),
          sliver: SliverList.list(
            children: [
              for (final section in sections)
                Padding(
                  key: section.key == null ? null : ValueKey(section.key),
                  padding: const EdgeInsets.only(
                    bottom: PreviewStyle.sectionGap,
                  ),
                  child: section,
                ),
            ],
          ),
        ),
        if (listSliver case final list?)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              padding.left + PreviewStyle.pageInset,
              0,
              padding.right + PreviewStyle.pageInset,
              bottomInset + PreviewStyle.pageInset,
            ),
            sliver: list,
          ),
      ],
    );
    final bar = bottomBar;
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: Column(
        children: [
          Expanded(child: scroll),
          if (bar != null)
            SafeArea(
              top: false,
              minimum: EdgeInsets.only(bottom: chrome.bottomInset),
              child: bar,
            ),
        ],
      ),
    );
  }
}

class PreviewSection extends StatelessWidget {
  const PreviewSection({super.key, this.title, required this.rows});

  final String? title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => CupertinoListSection.insetGrouped(
    margin: EdgeInsets.zero,
    decoration: PreviewStyle.cardDecoration(context),
    header: title == null ? null : Semantics(header: true, child: Text(title!)),
    children: rows,
  );
}

class PreviewRow extends StatelessWidget {
  const PreviewRow({
    super.key,
    required this.label,
    this.detail,
    this.value,
    this.valueStyle,
    this.leading,
    this.trailing,
    this.selected,
    this.onTap,
  });

  final String label;
  final String? detail;
  final String? value;
  final TextStyle? valueStyle;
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
              style:
                  valueStyle ??
                  TextStyle(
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
    return Semantics(
      container: true,
      button: onTap == null ? null : true,
      selected: selected,
      child: tile,
    );
  }
}

class PreviewStatusCard extends StatelessWidget {
  const PreviewStatusCard({
    super.key,
    required this.status,
    required this.detail,
    required this.color,
    this.caption,
    this.footer,
  });

  final String status;
  final String detail;
  final CupertinoDynamicColor color;
  final String? caption;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: PreviewStyle.cardDecoration(context),
    child: Padding(
      padding: const EdgeInsets.all(PreviewStyle.pageInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  CupertinoIcons.circle_fill,
                  size: 10,
                  color: color.resolveFrom(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            style: TextStyle(
              fontSize: 14,
              color: PreviewStyle.secondaryText(context),
            ),
          ),
          if (caption case final text?) ...[
            const SizedBox(height: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: PreviewStyle.secondaryText(context),
              ),
            ),
          ],
          if (footer case final widget?) ...[
            const SizedBox(height: 12),
            widget,
          ],
        ],
      ),
    ),
  );
}
