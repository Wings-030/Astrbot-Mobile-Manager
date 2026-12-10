// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import 'glass_surface.dart';
import 'preview_style.dart';

typedef PreviewTab = ({String label, IconData icon, WidgetBuilder builder});

class PreviewTabs extends StatefulWidget {
  const PreviewTabs({
    super.key,
    required this.tabs,
    required this.theme,
    required this.glassMode,
    required this.reduceTransparency,
    required this.systemReduceTransparency,
    this.initialTab = 0,
    this.onTabSelected,
  });

  final List<PreviewTab> tabs;
  final PreviewTheme theme;
  final GlassMode glassMode;
  final bool reduceTransparency;
  final bool systemReduceTransparency;
  final int initialTab;
  final ValueChanged<int>? onTabSelected;

  static void select(BuildContext context, int index) =>
      context.findAncestorStateOfType<_PreviewTabsState>()!._select(index);

  @override
  State<PreviewTabs> createState() => _PreviewTabsState();
}

class _PreviewTabsState extends State<PreviewTabs> {
  late final _navigators = List.generate(
    widget.tabs.length,
    (_) => GlobalKey<NavigatorState>(),
  );
  late final _heroes = List.generate(
    widget.tabs.length,
    (_) => CupertinoApp.createCupertinoHeroController(),
  );
  late int _current = widget.initialTab;

  void _select(int index) {
    if (index == _current) {
      final navigator = _navigators[index].currentState!;
      if (!navigator.canPop()) return;
      PreviewStyle.selectionFeedback();
      navigator.popUntil((route) => route.isFirst);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    PreviewStyle.selectionFeedback();
    setState(() => _current = index);
    widget.onTabSelected?.call(index);
  }

  Widget _navigator(int index) {
    final selected = index == _current;
    final key = _navigators[index];
    return NavigatorPopHandler<void>(
      enabled: selected,
      onPopWithResult: (_) {
        if (selected) unawaited(key.currentState!.maybePop());
      },
      child: TickerMode(
        enabled: selected,
        child: ExcludeFocus(
          excluding: !selected,
          child: HeroControllerScope(
            controller: _heroes[index],
            child: Navigator(
              key: key,
              onGenerateRoute: (settings) => CupertinoPageRoute<void>(
                title: widget.tabs[index].label,
                settings: settings,
                builder: (context) => widget.tabs[index].builder(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final safe = MediaQuery.viewPaddingOf(context);
    final width = math.min(
      PreviewStyle.tabMaxWidth,
      MediaQuery.sizeOf(context).width -
          safe.horizontal -
          2 * PreviewStyle.pageInset,
    );
    final itemWidth =
        (width - 2 * PreviewStyle.tabPadding) / widget.tabs.length;
    final labelSize = MediaQuery.textScalerOf(context)
        .scale(PreviewStyle.tabLabelSize);
    // All four labels have two Chinese characters. Reserve a second line on narrow layouts.
    final labelLines = itemWidth >= 2 * labelSize + 2 ? 1 : 2;
    final labelHeight = labelSize * PreviewStyle.tabLabelHeight * labelLines;
    final itemHeight = math.max(
      PreviewStyle.targetSize,
      (PreviewStyle.tabIconSize + labelHeight + 14).ceilToDouble(),
    );
    final clearance =
        safe.bottom +
        PreviewStyle.tabGap +
        itemHeight +
        2 * PreviewStyle.tabPadding;

    return PreviewChrome(
      bottomInset: keyboard ? 0 : clearance,
      theme: widget.theme,
      glassMode: widget.glassMode,
      reduceTransparency: widget.reduceTransparency,
      systemReduceTransparency: widget.systemReduceTransparency,
      highContrast: MediaQuery.highContrastOf(context),
      child: PopScope<void>(
        canPop: _current == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop &&
              _current != 0 &&
              !_navigators[_current].currentState!.canPop()) {
            _select(0);
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            IndexedStack(
              index: _current,
              children: [
                for (var index = 0; index < widget.tabs.length; index++)
                  _navigator(index),
              ],
            ),
            if (!keyboard &&
                safe.bottom > 0 &&
                defaultTargetPlatform == TargetPlatform.android)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: safe.bottom,
                child: IgnorePointer(
                  child: ColoredBox(
                    color: CupertinoColors.systemGroupedBackground.resolveFrom(
                      context,
                    ),
                  ),
                ),
              ),
            if (!keyboard)
              Positioned(
                left: safe.left + PreviewStyle.pageInset,
                right: safe.right + PreviewStyle.pageInset,
                bottom: safe.bottom + PreviewStyle.tabGap,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: PreviewStyle.tabMaxWidth,
                    ),
                    child: _FloatingTabs(
                      tabs: widget.tabs,
                      selected: _current,
                      itemHeight: itemHeight,
                      onSelect: _select,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FloatingTabs extends StatelessWidget {
  const _FloatingTabs({
    required this.tabs,
    required this.selected,
    required this.itemHeight,
    required this.onSelect,
  });

  final List<PreviewTab> tabs;
  final int selected;
  final double itemHeight;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => GlassSurface(
    key: const ValueKey('floating-tab-bar'),
    height: itemHeight + 2 * PreviewStyle.tabPadding,
    child: Padding(
      padding: const EdgeInsets.all(PreviewStyle.tabPadding),
      child: Row(
        children: [
          for (var index = 0; index < tabs.length; index++)
            Expanded(child: _item(context, index)),
        ],
      ),
    ),
  );

  Widget _item(BuildContext context, int index) {
    final tab = tabs[index];
    final active = index == selected;
    final accent = CupertinoTheme.of(context).primaryColor;
    final label = CupertinoColors.label.resolveFrom(context);
    final foreground = active ? label : label.withValues(alpha: 0.80);
    return Semantics(
      label: tab.label,
      selected: active,
      child: CupertinoButton(
        key: ValueKey('tab-${tab.label}'),
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        onPressed: () => onSelect(index),
        child: SizedBox(
          height: itemHeight,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: active ? accent.withValues(alpha: 0.13) : null,
              borderRadius: const BorderRadius.all(Radius.circular(1024)),
            ),
            child: ExcludeSemantics(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    tab.icon,
                    size: PreviewStyle.tabIconSize,
                    color: active ? accent : foreground,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tab.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      color: foreground,
                      fontSize: PreviewStyle.tabLabelSize,
                      height: PreviewStyle.tabLabelHeight,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
