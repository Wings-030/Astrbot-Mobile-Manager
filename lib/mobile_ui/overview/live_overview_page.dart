// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../../models/connection_profile.dart';
import '../../services/connection_controller.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import 'activity_metric.dart';
import 'activity_summary.dart';

class LiveOverviewPage extends StatefulWidget {
  const LiveOverviewPage({
    super.key,
    required this.connection,
    required this.profile,
    required this.origin,
  });

  final ConnectionController connection;
  final ConnectionProfile profile;
  final Uri origin;

  @override
  State<LiveOverviewPage> createState() => _LiveOverviewPageState();
}

class _LiveOverviewPageState extends State<LiveOverviewPage> {
  late final _api = AstrBotApi(widget.origin);
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  AstrBotOverview? _overview;
  _ServiceGroup? _expanded;
  String? _message;
  bool _verificationRequired = false;
  bool _busy = false;
  late bool _wasOnline;

  bool get _sameServer =>
      widget.connection.profile?.dashboardIdentity ==
      widget.profile.dashboardIdentity;

  bool get _online =>
      _sameServer &&
      widget.connection.uri == widget.origin &&
      widget.connection.phase == ConnectionPhase.connected;

  @override
  void initState() {
    super.initState();
    _wasOnline = _online;
    widget.connection.addListener(_connectionChanged);
  }

  void _connectionChanged() {
    final reconnection = _online && !_wasOnline;
    _wasOnline = _online;
    setState(() {
      if (!_sameServer || widget.connection.uri != widget.origin) {
        _api.clearSession();
        _overview = null;
        _message = null;
      }
    });
    if (reconnection && _api.signedIn) unawaited(_fetch());
  }

  @override
  void dispose() {
    widget.connection.removeListener(_connectionChanged);
    _api.close();
    _username.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final username = _username.text.trim();
    final password = _password.text;
    final code = _code.text.trim();
    if (username.isEmpty || password.isEmpty) {
      setState(() => _message = '请输入 AstrBot 面板的用户名和密码。');
      return;
    }
    if (_verificationRequired && !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _message = '请输入 6 位动态验证码。');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(
      _fetch(
        authorize: () => _api.signIn(
          username: username,
          password: password,
          code: _verificationRequired ? code : null,
        ),
      ),
    );
  }

  Future<void> _fetch({Future<void> Function()? authorize}) async {
    if (_busy || !_online) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (authorize != null) {
        await authorize();
        if (!mounted) return;
        _password.clear();
        _code.clear();
        _verificationRequired = false;
      }
      if (!_online) {
        if (!_sameServer || widget.connection.uri != widget.origin) {
          _api.clearSession();
        }
        return;
      }
      final overview = await _api.fetchOverview();
      if (mounted && _online) _overview = overview;
    } on AstrBotApiException catch (error) {
      if (!mounted || !_online) return;
      _message = error.problem.message;
      if (error.problem == AstrBotApiProblem.verificationRequired) {
        _verificationRequired = true;
      }
      if (error.problem == AstrBotApiProblem.expired) {
        _api.clearSession();
        _overview = null;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _signOut() {
    setState(() {
      _api.clearSession();
      _overview = null;
      _expanded = null;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final online = _online;
    final data = _overview;
    return PreviewChrome(
      bottomInset: MediaQuery.paddingOf(context).bottom,
      theme: PreviewTheme.system,
      glassMode: GlassMode.solid,
      reduceTransparency: false,
      systemReduceTransparency: false,
      highContrast: MediaQuery.highContrastOf(context),
      child: PreviewPage(
        title: '实时概览',
        trailing: _api.signedIn
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: online && !_busy ? _fetch : null,
                child: const Icon(
                  CupertinoIcons.refresh,
                  semanticLabel: '刷新实时数据',
                ),
              )
            : null,
        sections: [
          if (!online)
            PreviewStatusCard(
              status: 'SSH 连接中断',
              detail: data == null ? '请返回连接页检查连接。' : '当前显示上次读取的数据。',
              color: CupertinoColors.systemRed,
            ),
          if (online && !_api.signedIn) _loginForm(),
          if (_busy) const Center(child: CupertinoActivityIndicator()),
          if (_message case final String message when online)
            Semantics(liveRegion: true, child: Text(message)),
          if (online && _api.signedIn && data == null && !_busy)
            PreviewSection(
              rows: [PreviewRow(label: '重新读取', onTap: _fetch)],
            ),
          if (data != null) ..._dashboard(context, data, online),
          if (_api.signedIn && !_busy)
            PreviewSection(
              rows: [PreviewRow(label: '退出实时概览登录', onTap: _signOut)],
            ),
        ],
      ),
    );
  }

  Widget _loginForm() => PreviewSection(
    title: '登录 AstrBot 面板',
    rows: [
      _field('面板用户名', _username, inputAction: TextInputAction.next),
      _field('面板密码', _password, secret: true),
      if (_verificationRequired)
        _field('动态验证码', _code, keyboardType: TextInputType.number),
      PreviewRow(label: '登录并读取实时数据', onTap: _busy ? null : _submit),
    ],
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    bool secret = false,
    TextInputType? keyboardType,
    TextInputAction inputAction = TextInputAction.done,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Semantics(
      label: label,
      child: CupertinoTextField(
        controller: controller,
        placeholder: label,
        enabled: !_busy,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: !secret && keyboardType == null,
        enableIMEPersonalizedLearning: !secret && keyboardType == null,
        keyboardType: keyboardType,
        textInputAction: inputAction,
        onSubmitted: inputAction == TextInputAction.done && !_busy
            ? (_) => _submit()
            : null,
        padding: const EdgeInsets.all(12),
      ),
    ),
  );

  Iterable<Widget> _dashboard(
    BuildContext context,
    AstrBotOverview data,
    bool online,
  ) sync* {
    final lastUpdated = data.fetchedAt.toLocal();
    final clock =
        '${lastUpdated.month}/${lastUpdated.day} '
        '${lastUpdated.hour.toString().padLeft(2, '0')}:${lastUpdated.minute.toString().padLeft(2, '0')}';
    final uptime = data.startedAt == null
        ? null
        : data.fetchedAt.difference(data.startedAt!);
    final platformError =
        data.platforms?.any((item) => item.status == '异常') ?? false;
    final healthy = online && _message == null;
    yield PreviewStatusCard(
      status: healthy ? (platformError ? '部分消息平台异常' : '面板 API 可访问') : '上次同步',
      detail: [
        widget.profile.host,
        if (uptime != null) '已运行 ${uptime.inDays} 天 ${uptime.inHours % 24} 小时',
        '更新于 $clock',
      ].join(' · '),
      color: healthy && !platformError
          ? CupertinoColors.systemGreen
          : CupertinoColors.systemOrange,
    );
    yield Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '今日活动 · 服务器时区',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ActivitySummaries(
          messages: ActivitySummary(
            metric: ActivityMetric.messages,
            total: data.today.messages,
            series: data.messageSeries,
            detail: _yesterday(
              ActivityMetric.messages,
              data.yesterday.messages,
            ),
          ),
          tokens: ActivitySummary(
            metric: ActivityMetric.tokens,
            total: data.today.tokens,
            series: data.tokenSeries,
            detail: _yesterday(ActivityMetric.tokens, data.yesterday.tokens),
          ),
        ),
        if (data.messageSeries.isNotEmpty || data.tokenSeries.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '图表展示近 24 小时的服务端统计。',
            style: TextStyle(color: PreviewStyle.secondaryText(context)),
          ),
        ],
      ],
    );
    yield PreviewSection(
      rows: [
        PreviewRow(
          label: '今日活跃会话',
          value: data.today.activeSessions?.toString() ?? '暂无数据',
        ),
      ],
    );
    yield PreviewSection(
      title: '服务状态',
      rows: [
        for (final group in _ServiceGroup.values) ..._serviceRows(group, data),
      ],
    );
  }

  String? _yesterday(ActivityMetric metric, int? value) =>
      value == null ? null : '昨日 ${metric.exact(value)}';

  Iterable<Widget> _serviceRows(
    _ServiceGroup group,
    AstrBotOverview data,
  ) sync* {
    final services = switch (group) {
      _ServiceGroup.platforms => data.platforms,
      _ServiceGroup.providers => data.providers,
      _ServiceGroup.plugins => data.plugins,
    };
    yield PreviewRow(
      label: group.label,
      value: services == null
          ? '暂无法读取'
          : '${services.where((item) => item.status == group.active).length} 个${group.active}',
      selected: services == null ? null : group == _expanded,
      trailing: services == null
          ? null
          : Icon(
              group == _expanded
                  ? CupertinoIcons.chevron_up
                  : CupertinoIcons.chevron_down,
              size: 16,
            ),
      onTap: services == null
          ? null
          : () => setState(() => _expanded = _expanded == group ? null : group),
    );
    if (services == null || group != _expanded) return;
    if (services.isEmpty) {
      yield const PreviewRow(label: '暂无记录');
    }
    for (final service in services) {
      yield PreviewRow(
        label: service.name,
        detail: service.detail,
        value: service.status,
      );
    }
  }
}

enum _ServiceGroup {
  platforms('消息平台', '运行中'),
  providers('模型提供商', '已启用'),
  plugins('插件', '已启用');

  const _ServiceGroup(this.label, this.active);
  final String label;
  final String active;
}
