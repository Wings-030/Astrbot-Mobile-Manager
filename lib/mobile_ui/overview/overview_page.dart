// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_data.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.data});

  final DemoSnapshot data;

  @override
  Widget build(BuildContext context) {
    final (status, color) = switch ((data.connected, data.hasServiceFailures)) {
      (false, _) => ('连接中断', CupertinoColors.systemOrange),
      (true, true) => ('部分服务异常', CupertinoColors.systemOrange),
      (true, false) => ('运行正常', CupertinoColors.systemGreen),
    };
    final uptime = data.observedAt.difference(data.startedAt);
    final serverTime = data.lastUpdated.add(demoTimeZone);
    final hours = serverTime.hour.toString().padLeft(2, '0');
    final minutes = serverTime.minute.toString().padLeft(2, '0');
    Widget reading(String value) => Text(
      value,
      style: TextStyle(
        color: CupertinoColors.label.resolveFrom(context),
        fontWeight: FontWeight.w600,
      ),
    );

    return PreviewPage(
      title: '概览',
      sections: [
        PreviewSection(
          title: '实例状态',
          rows: [
            CupertinoListTile.notched(
              leading: Icon(
                CupertinoIcons.circle_fill,
                size: 10,
                color: CupertinoDynamicColor.resolve(color, context),
              ),
              title: Text(status),
              subtitle: Text(
                data.connected
                    ? '香港服务器 · 已运行 ${uptime.inDays} 天 ${uptime.inHours % 24} 小时'
                    : '香港服务器 · 最后更新 $hours:$minutes',
                maxLines: 3,
                overflow: TextOverflow.visible,
              ),
            ),
          ],
        ),
        PreviewSection(
          title: data.connected ? '今日活动' : '最近活动',
          rows: [
            if (data.todayActivity.isEmpty)
              const CupertinoListTile.notched(title: Text('暂无活动数据'))
            else ...[
              CupertinoListTile.notched(
                title: const Text('消息'),
                additionalInfo: reading(_groupThousands(data.todayMessages)),
              ),
              CupertinoListTile.notched(
                title: const Text('Token'),
                additionalInfo: reading(_groupThousands(data.todayTokens)),
              ),
            ],
          ],
        ),
        PreviewSection(
          title: data.connected ? '服务状态' : '最后已知服务状态',
          rows: [
            CupertinoListTile.notched(
              title: const Text('消息平台'),
              additionalInfo: reading('${data.onlinePlatforms} 个在线'),
            ),
            CupertinoListTile.notched(
              title: const Text('模型提供商'),
              additionalInfo: reading('${data.availableProviders} 个可用'),
            ),
            CupertinoListTile.notched(
              title: const Text('插件'),
              additionalInfo: reading('${data.enabledPlugins} 个已启用'),
            ),
          ],
        ),
      ],
    );
  }

  String _groupThousands(int value) =>
      '$value'.replaceAllMapped(RegExp(r'\d(?=(\d{3})+$)'), (m) => '${m[0]},');
}
