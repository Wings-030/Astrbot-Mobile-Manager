// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';

class MaterialPreviewPage extends StatelessWidget {
  const MaterialPreviewPage({super.key, required this.onSelected});

  final ValueChanged<GlassMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final chrome = PreviewChrome.of(context);
    return PreviewPage(
      title: '材质对照',
      sections: [
        PreviewSection(
          title: '标签栏材质',
          rows: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: CupertinoSlidingSegmentedControl<GlassMode>(
                groupValue: chrome.glassMode,
                children: {
                  for (final mode in GlassMode.values)
                    mode: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: PreviewStyle.targetSize,
                      ),
                      child: Center(child: Text(mode.label)),
                    ),
                },
                onValueChanged: (mode) {
                  if (mode == null || mode == chrome.glassMode) return;
                  PreviewStyle.selectionFeedback();
                  onSelected(mode);
                },
              ),
            ),
          ],
        ),
        const Text('滚动线条经过标签栏。「自动」会在设备支持时启用边缘折射。'),
        Semantics(
          label: '用于比较背景采样的蓝色和紫色线条',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(PreviewStyle.rowRadius),
            child: ColoredBox(
              color: CupertinoColors.secondarySystemGroupedBackground
                  .resolveFrom(context),
              child: CustomPaint(
                size: const Size.fromHeight(680),
                painter: _SampleLines(
                  blue: CupertinoColors.systemBlue.resolveFrom(context),
                  purple: CupertinoColors.systemPurple.resolveFrom(context),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SampleLines extends CustomPainter {
  const _SampleLines({required this.blue, required this.purple});

  final Color blue;
  final Color purple;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..strokeWidth = 4;
    var useBlue = true;
    for (double y = -size.width; y < size.height; y += 24) {
      line.color = useBlue ? blue : purple;
      useBlue = !useBlue;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y + size.width * 0.55),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_SampleLines oldDelegate) =>
      blue != oldDelegate.blue || purple != oldDelegate.purple;
}
