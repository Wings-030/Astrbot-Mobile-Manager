// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'activity_metric.dart';
import 'activity_trend_readings.dart';

class LiveActivityTrendPage extends StatefulWidget {
  const LiveActivityTrendPage({
    super.key,
    required this.session,
    required this.metric,
  });

  final DashboardSession session;
  final ActivityMetric metric;

  @override
  State<LiveActivityTrendPage> createState() => _LiveActivityTrendPageState();
}

class _LiveActivityTrendPageState extends State<LiveActivityTrendPage> {
  bool _weekly = false;
  int? _selected;
  late Future<List<DashboardPoint>> _data = _fetch();

  Future<List<DashboardPoint>> _fetch() async => widget.session.api.fetchTrend(
    tokens: widget.metric == ActivityMetric.tokens,
    weekly: _weekly,
  );

  void _reload() => setState(() {
    _selected = null;
    _data = _fetch();
  });

  void _selectRange(bool? value) {
    if (value == null || value == _weekly) return;
    PreviewStyle.selectionFeedback();
    _weekly = value;
    _reload();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.metric.trendTitle,
    sections: [
      CupertinoSlidingSegmentedControl<bool>(
        groupValue: _weekly,
        onValueChanged: _selectRange,
        children: const {
          false: Padding(padding: EdgeInsets.all(12), child: Text('近 24 小时')),
          true: Padding(padding: EdgeInsets.all(12), child: Text('近 7 天')),
        },
      ),
      DashboardData(
        future: _data,
        onRetry: _reload,
        builder: (context, points) => ActivityTrendReadings(
          metric: widget.metric,
          points: points,
          selected: _selected ?? points.length - 1,
          onSelect: (index) => setState(() => _selected = index),
          formatTime: (at) {
            final local = at.toLocal();
            final hour = local.hour.toString().padLeft(2, '0');
            final minute = local.minute.toString().padLeft(2, '0');
            return '${local.month}/${local.day} $hour:$minute';
          },
          rangeLabel: _weekly ? '近 7 天' : '近 24 小时',
          detailsTitle: '分时明细 · 本机时区',
          newestFirst: true,
        ),
      ),
    ],
  );
}
