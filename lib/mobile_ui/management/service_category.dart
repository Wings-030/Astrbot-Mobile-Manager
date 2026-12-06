// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

enum ServiceCategory {
  platforms(
    '消息平台',
    CupertinoIcons.antenna_radiowaves_left_right,
    CupertinoColors.systemGreen,
  ),
  providers('模型提供商', CupertinoIcons.sparkles, CupertinoColors.systemBlue),
  plugins('插件', CupertinoIcons.square_grid_2x2, CupertinoColors.systemPurple);

  const ServiceCategory(this.title, this.icon, this.color);

  final String title;
  final IconData icon;
  final CupertinoDynamicColor color;
}

class ServiceIcon extends StatelessWidget {
  const ServiceIcon({super.key, required this.category});

  final ServiceCategory category;

  @override
  Widget build(BuildContext context) {
    final tone = category.color.resolveFrom(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.17),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(child: Icon(category.icon, color: tone, size: 17)),
      ),
    );
  }
}
