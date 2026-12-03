// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class PreviewStyle {
  static const pageInset = 16.0;
  static const sectionGap = 20.0;
  static const rowRadius = 16.0;
  static const tabGap = 8.0;
  static const tabPadding = 4.0;
  static const tabIconSize = 23.0;
  static const tabLabelSize = 11.0;
  static const tabLabelHeight = 1.25;
  static const tabMaxWidth = 480.0;
  static const transitionDuration = Duration(milliseconds: 290);
  static const reducedTransitionDuration = Duration(milliseconds: 100);

  static double get targetSize =>
      defaultTargetPlatform == TargetPlatform.iOS ? 44 : 48;

  static BoxDecoration cardDecoration(BuildContext context) => BoxDecoration(
    color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    ),
    borderRadius: BorderRadius.circular(rowRadius),
  );

  static Color secondaryText(BuildContext context) =>
      CupertinoColors.label.resolveFrom(context).withValues(alpha: 0.68);

  static void selectionFeedback() {
    unawaited(HapticFeedback.selectionClick());
  }
}

enum PreviewTheme {
  system('跟随系统', null),
  light('浅色', Brightness.light),
  dark('深色', Brightness.dark);

  const PreviewTheme(this.label, this.brightness);

  final String label;
  final Brightness? brightness;
}

enum GlassMode {
  automatic('自动'),
  frosted('磨砂'),
  solid('实色');

  const GlassMode(this.label);

  final String label;
}

class PreviewChrome extends InheritedWidget {
  const PreviewChrome({
    super.key,
    required this.bottomInset,
    required this.theme,
    required this.glassMode,
    required this.reduceTransparency,
    required this.systemReduceTransparency,
    required this.highContrast,
    required super.child,
  });

  final double bottomInset;
  final PreviewTheme theme;
  final GlassMode glassMode;
  final bool reduceTransparency;
  final bool systemReduceTransparency;
  final bool highContrast;

  bool get opaque =>
      reduceTransparency ||
      systemReduceTransparency ||
      highContrast ||
      glassMode == GlassMode.solid;

  static PreviewChrome of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PreviewChrome>()!;

  @override
  bool updateShouldNotify(PreviewChrome oldWidget) =>
      bottomInset != oldWidget.bottomInset ||
      theme != oldWidget.theme ||
      glassMode != oldWidget.glassMode ||
      reduceTransparency != oldWidget.reduceTransparency ||
      systemReduceTransparency != oldWidget.systemReduceTransparency ||
      highContrast != oldWidget.highContrast;
}
