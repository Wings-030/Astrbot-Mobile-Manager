// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

enum ActivityChartStyle { line, bars }

class ActivityChart extends StatelessWidget {
  const ActivityChart({
    super.key,
    required this.values,
    required this.style,
    required this.color,
    required this.summary,
    this.selectedIndex,
    this.onSelect,
  });

  final List<int> values;
  final ActivityChartStyle style;
  final Color color;
  final String summary;
  final int? selectedIndex;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final plot = CustomPaint(
      painter: _ActivityPainter(
        values: values,
        style: style,
        color: color,
        selectedIndex: selectedIndex,
      ),
      child: const SizedBox.expand(),
    );
    return Semantics(
      image: true,
      label: summary,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final onSelect = this.onSelect;
          if (onSelect == null || values.isEmpty) return plot;

          void select(Offset position) {
            final fraction = (position.dx / constraints.maxWidth).clamp(
              0.0,
              1.0,
            );
            onSelect(
              math.min(values.length - 1, (fraction * values.length).floor()),
            );
          }

          return GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => select(details.localPosition),
            onHorizontalDragUpdate: (details) => select(details.localPosition),
            child: plot,
          );
        },
      ),
    );
  }
}

class _ActivityPainter extends CustomPainter {
  const _ActivityPainter({
    required this.values,
    required this.style,
    required this.color,
    required this.selectedIndex,
  });

  final List<int> values;
  final ActivityChartStyle style;
  final Color color;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.isEmpty) return;
    final interval = size.width / values.length;
    final span = math.max(1, values.reduce(math.max));
    final floor = size.height - 4;
    Offset point(int index) => Offset(
      (index + 0.5) * interval,
      floor - math.max(0, floor - 8) * (values[index] / span),
    );

    final selected = selectedIndex;
    if (selected != null) {
      final x = point(selected).dx;
      canvas.drawLine(
        Offset(x, 2),
        Offset(x, floor),
        Paint()
          ..color = color.withValues(alpha: 0.24)
          ..strokeWidth = 1,
      );
    }
    switch (style) {
      case ActivityChartStyle.line:
        final first = point(0);
        final path = Path()..moveTo(first.dx, first.dy);
        for (var i = 1; i < values.length; i++) {
          final next = point(i);
          path.lineTo(next.dx, next.dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 2,
        );
        if (selected != null || values.length == 1) {
          canvas.drawCircle(point(selected ?? 0), 4, Paint()..color = color);
        }
      case ActivityChartStyle.bars:
        final barWidth = math.min(20.0, interval * 0.56);
        for (var i = 0; i < values.length; i++) {
          final center = point(i);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(
                center.dx - barWidth / 2,
                center.dy,
                center.dx + barWidth / 2,
                floor,
              ),
              const Radius.circular(3),
            ),
            Paint()..color = color.withValues(alpha: i == selected ? 1 : 0.70),
          );
        }
    }
  }

  @override
  bool shouldRepaint(_ActivityPainter oldDelegate) =>
      !listEquals(values, oldDelegate.values) ||
      style != oldDelegate.style ||
      color != oldDelegate.color ||
      selectedIndex != oldDelegate.selectedIndex;
}
