// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../../services/connection_controller.dart';
import '../components/preview_page.dart';
import '../components/preview_tabs.dart';
import '../connected/dashboard_session.dart';
import '../connected/dashboard_feedback.dart';
import '../management/live_management_page.dart';
import '../management/service_list_page.dart';
import 'activity_metric.dart';
import 'activity_summary.dart';
import 'live_activity_trend_page.dart';
import 'overview_page.dart';

class LiveOverviewPage extends StatefulWidget {
  const LiveOverviewPage({
    super.key,
    required this.session,
    required this.onOpenWebUi,
  });

  final DashboardSession session;
  final VoidCallback onOpenWebUi;

  @override
  State<LiveOverviewPage> createState() => _LiveOverviewPageState();
}

class _LiveOverviewPageState extends State<LiveOverviewPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  String? _loginMessage;
  bool _verificationRequired = false;
  bool _signingIn = false;

  DashboardSession get _session => widget.session;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final username = _username.text.trim();
    final password = _password.text;
    final code = _code.text.trim();
    if (_signingIn || _session.restoring || !_session.online) return;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _loginMessage = '请输入 AstrBot 面板的用户名和密码。');
      return;
    }
    if (_verificationRequired && !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _loginMessage = '请输入 6 位动态验证码。');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _signingIn = true;
      _loginMessage = null;
    });
    try {
      await _session.signIn(
        username,
        password,
        code: _verificationRequired ? code : null,
      );
    } on AstrBotApiException catch (error) {
      if (!mounted) return;
      _loginMessage = error.problem.message;
      if (error.problem == AstrBotApiProblem.verificationRequired) {
        _verificationRequired = true;
      }
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) {
      if (!_session.authenticated) return _loginPage();
      final data = _session.overview;
      final stale = !_session.online || _session.overviewProblem != null;
      final platformError =
          data?.platforms?.any((item) => item.status == '异常') ?? false;
      final startedAt = data?.startedAt;
      final uptime = startedAt == null
          ? null
          : data!.fetchedAt.difference(startedAt);
      return OverviewLayout(
        onOpenSettings: () => PreviewTabs.select(context, 3),
        activityTitle: stale ? '最近活动' : '今日活动',
        servicesTitle: stale ? '最后已知服务状态' : '服务状态',
        statusCard: PreviewStatusCard(
          status: !_session.online
              ? '连接中断'
              : stale
              ? '读取失败'
              : data == null
              ? '正在读取服务器数据'
              : platformError
              ? '部分服务异常'
              : 'AstrBot 正常运行',
          color: !_session.online
              ? CupertinoColors.systemRed
              : stale || platformError
              ? CupertinoColors.systemOrange
              : CupertinoColors.systemGreen,
          detail: [
            _session.profile.host,
            if (uptime != null)
              uptime.inDays == 0
                  ? '已运行 ${uptime.inHours} 小时'
                  : '已运行 ${uptime.inDays} 天 ${uptime.inHours % 24} 小时',
            if (stale && data != null)
              '更新于 ${activityTime(data.fetchedAt, date: false)}',
          ].join(' · '),
        ),
        messages: _summary(context, data, ActivityMetric.messages),
        tokens: _summary(context, data, ActivityMetric.tokens),
        serviceRows: [
          for (final category in ServiceCategory.values)
            OverviewServiceRow(
              category: category,
              value: liveServiceSummary(data, category),
              onTap: _session.online
                  ? () => openLiveResource(
                      context,
                      _session,
                      LiveResource.service(category),
                    )
                  : null,
            ),
        ],
        extraSections: [
          if (_session.loadingOverview)
            const Center(child: CupertinoActivityIndicator()),
          if (_session.overviewProblem case final problem?)
            DashboardFailure(
              AstrBotApiException(problem),
              onRetry: _session.refreshOverview,
            ),
          PreviewSection(
            rows: [
              if (data != null)
                PreviewRow(
                  label: '今日活跃会话',
                  value: data.today.activeSessions?.toString() ?? '暂无数据',
                ),
              if (_session.online)
                PreviewRow(
                  label: '刷新概览',
                  onTap: _session.loadingOverview
                      ? null
                      : _session.refreshOverview,
                ),
              if (_session.connection.phase == ConnectionPhase.error)
                PreviewRow(label: '重新连接 SSH', onTap: _session.connection.retry),
            ],
          ),
        ],
      );
    },
  );

  ActivitySummary _summary(
    BuildContext context,
    AstrBotOverview? data,
    ActivityMetric metric,
  ) {
    final messages = metric == ActivityMetric.messages;
    return ActivitySummary(
      metric: metric,
      total: messages ? data?.today.messages : data?.today.tokens,
      series: (messages ? data?.messageSeries : data?.tokenSeries) ?? const [],
      onTap: _session.online
          ? () => pushPreviewPage(
              context,
              title: metric.trendTitle,
              builder: (_) =>
                  LiveActivityTrendPage(session: _session, metric: metric),
            )
          : null,
    );
  }

  Widget _loginPage() => PreviewPage(
    title: '概览',
    sections: [
      if (_session.restoring)
        const PreviewSection(rows: [PreviewRow(label: '正在恢复面板登录')])
      else if (_session.online)
        PreviewSection(
          title: '登录 AstrBot 面板',
          rows: [
            _field('面板用户名', _username, inputAction: TextInputAction.next),
            _field('面板密码', _password, secret: true),
            if (_verificationRequired) _field('动态验证码', _code, number: true),
            PreviewRow(label: '登录', onTap: _signingIn ? null : _signIn),
          ],
        )
      else
        PreviewStatusCard(
          status: 'SSH 连接中断',
          color: CupertinoColors.systemRed,
          detail: _session.profile.host,
        ),
      if (_signingIn) const Center(child: CupertinoActivityIndicator()),
      if ((_loginMessage ?? _session.overviewProblem?.message)
          case final String message)
        PreviewSection(rows: [PreviewRow(label: message)]),
      PreviewSection(
        rows: [
          if (_session.online && _session.canRetryRestore)
            PreviewRow(
              label: _session.pendingCredentialRemoval
                  ? '重试清除本机登录凭据'
                  : '重试恢复面板登录',
              onTap: _signingIn ? null : _session.retryRestore,
            ),
          if (_session.connection.phase == ConnectionPhase.error)
            PreviewRow(label: '重新连接 SSH', onTap: _session.connection.retry),
          PreviewRow(
            label: '打开 WebUI',
            onTap: _session.online ? widget.onOpenWebUi : null,
          ),
        ],
      ),
    ],
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    bool secret = false,
    bool number = false,
    TextInputAction inputAction = TextInputAction.done,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Semantics(
      label: label,
      child: CupertinoTextField(
        controller: controller,
        placeholder: label,
        enabled: !_signingIn,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: !secret && !number,
        enableIMEPersonalizedLearning: !secret && !number,
        keyboardType: number ? TextInputType.number : null,
        textInputAction: inputAction,
        onSubmitted: inputAction == TextInputAction.done
            ? (_) => _signIn()
            : null,
        padding: const EdgeInsets.all(12),
      ),
    ),
  );
}
