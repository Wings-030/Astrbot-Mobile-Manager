// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_data.dart';
import 'activity_metric.dart';
import 'activity_trend_readings.dart';

class ActivityTrendPage extends StatefulWidget {
  const ActivityTrendPage({
    super.key,
    required this.metric,
    required this.data,
    this.allowFiltering = false,
  });

  final ActivityMetric metric;
  final DemoSnapshot data;
  final bool allowFiltering;

  @override
  State<ActivityTrendPage> createState() => _ActivityTrendPageState();
}

class _ActivityTrendPageState extends State<ActivityTrendPage> {
  DemoActivityRange _range = DemoActivityRange.day;
  DateTime? _selectedAt;
  String? _source;

  void _select(DateTime at) {
    if (at == _selectedAt) return;
    setState(() => _selectedAt = at);
  }

  void _selectRange(DemoActivityRange? range) {
    if (range == null || range == _range) return;
    PreviewStyle.selectionFeedback();
    setState(() {
      _range = range;
      _selectedAt = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final metric = widget.metric;
    final data = widget.data;
    final messages = metric == ActivityMetric.messages;
    final options = messages
        ? const ['Telegram', '微信']
        : const ['对话模型', '视觉模型'];
    final sourceLabel = messages ? '平台' : '模型来源';
    final buckets = data.activityBuckets(
      _range,
      include: _source == null
          ? null
          : (entry) => options[entry.at.hour % options.length] == _source,
    );
    final day = _range == DemoActivityRange.day;
    final since = day ? '当日' : '近 7 天';
    final match = buckets.indexWhere((bucket) => bucket.at == _selectedAt);
    final index = match < 0 ? buckets.length - 1 : match;

    return PreviewPage(
      title: metric.trendTitle,
      sections: [
        CupertinoSlidingSegmentedControl<DemoActivityRange>(
          groupValue: _range,
          onValueChanged: _selectRange,
          children: {
            for (final range in DemoActivityRange.values)
              range: ConstrainedBox(
                constraints: BoxConstraints(minHeight: PreviewStyle.targetSize),
                child: Center(
                  child: Text(range == DemoActivityRange.day ? '日' : '周'),
                ),
              ),
          },
        ),
        if (widget.allowFiltering)
          PreviewSection(
            rows: [
              PreviewRow(
                label: sourceLabel,
                value: _source ?? '全部',
                onTap: () async {
                  final selected = await chatOptions(context, sourceLabel, {
                    for (final name in ['全部', ...options]) name: name,
                  });
                  if (selected == null || !mounted) return;
                  setState(() {
                    _source = selected == '全部' ? null : selected;
                    _selectedAt = null;
                  });
                },
              ),
            ],
          ),
        if (!data.connected)
          Text(
            data.lastUpdated == null
                ? '连接中断'
                : '连接中断 · 最后更新 ${activityTime(data.lastUpdated!, date: true)} ${activityTime(data.lastUpdated!, date: false)}',
            style: TextStyle(color: PreviewStyle.secondaryText(context)),
          ),
        ActivityTrendReadings(
          metric: metric,
          points: [
            for (final bucket in buckets)
              (at: bucket.at, value: metric.value(bucket)),
          ],
          selected: index,
          onSelect: (index) => _select(buckets[index].at),
          formatTime: (at) => activityTime(at, date: !day),
          rangeLabel: since,
          detailsTitle: day ? '分时明细' : '每日明细',
        ),
      ],
    );
  }
}
