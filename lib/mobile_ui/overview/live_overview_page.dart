// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../../data/management/live_core_management_repository.dart';
import '../../data/management/profile_models.dart';
import '../../models/connection_problem.dart';
import '../../services/connection_controller.dart';
import '../components/dashboard_shell.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_session.dart';
import '../connected/dashboard_feedback.dart';
import '../management/live_management_page.dart';
import '../management/live_plugin_management_page.dart';
import '../management/plugin_workbench_page.dart';
import '../management/live_admin_widgets.dart';
import 'activity_metric.dart';
import 'live_activity_trend_page.dart';
import 'live_log_page.dart';
import 'overview_page.dart';
import 'overview_profile_models.dart';

class LiveOverviewPage extends StatefulWidget {
  const LiveOverviewPage({
    super.key,
    required this.session,
    required this.onOpenWebUi,
    this.onOpenPluginView,
    required this.onOpenConnection,
  });

  final DashboardSession session;
  final VoidCallback onOpenWebUi;
  final void Function(String plugin, String view)? onOpenPluginView;
  final VoidCallback onOpenConnection;

  @override
  State<LiveOverviewPage> createState() => _LiveOverviewPageState();
}

class _LiveOverviewPageState extends State<LiveOverviewPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  String? _loginMessage;
  bool _verificationRequired = false;
  bool _setupRequired = false;
  bool _signingIn = false;
  Timer? _refreshTimer;
  bool _visible = false;
  int _profileRefresh = 0;
  LiveProfileModelsRepository? _profileModels;

  DashboardSession get _session => widget.session;

  String get _offlineStatus =>
      _session.connection.problem == ConnectionProblem.dashboardApiUnavailable
      ? '面板 API 暂不可用'
      : '连接中断';

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          _visible) {
        final repository = _session.overviewRepository;
        final state = repository.state;
        if (!state.online && state.data != null) {
          setState(() {});
        }
        unawaited(repository.refresh());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;
    if (visible && !_visible) _profileRefresh++;
    _visible = visible;
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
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
    if (_verificationRequired && code.isEmpty) {
      setState(() => _loginMessage = '请输入动态验证码或恢复码。');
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
      if (error.problem == AstrBotApiProblem.setupRequired) {
        _setupRequired = true;
        _loginMessage = '服务器要求初始化账号或升级面板密码。';
      }
      if (error.problem == AstrBotApiProblem.verificationRequired) {
        _verificationRequired = true;
      }
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _initializeAccount() async {
    if (_signingIn || _session.restoring || !_session.online) return;
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _loginMessage = '请先填写初始用户名和密码。');
      return;
    }
    setState(() => _signingIn = true);
    try {
      final confirmation = await adminInput<String>(
        context,
        '再次输入初始密码',
        secret: true,
      );
      if (confirmation == null || !mounted) return;
      if (confirmation != password) {
        setState(() => _loginMessage = '两次输入的新密码不一致。');
        return;
      }
      await _session.initializeAccount(username, password, confirmation);
    } on AstrBotApiException catch (error) {
      if (mounted) setState(() => _loginMessage = error.problem.message);
    } finally {
      if (mounted) {
        _password.clear();
        setState(() => _signingIn = false);
      }
    }
  }

  Future<void> _upgradePassword() async {
    if (_signingIn || _session.restoring || !_session.online) return;
    final username = _username.text.trim();
    final current = _password.text;
    final verification = _code.text.trim();
    if (username.isEmpty ||
        current.isEmpty ||
        _verificationRequired && verification.isEmpty) {
      setState(() => _loginMessage = '请输入当前账号凭据和所需的验证码。');
      return;
    }
    setState(() => _signingIn = true);
    try {
      final next = await adminInput<String>(context, '新密码', secret: true);
      if (next == null || next.isEmpty || !mounted) return;
      final confirmed = await adminInput<String>(
        context,
        '再次输入新密码',
        secret: true,
      );
      if (confirmed == null || !mounted) return;
      if (confirmed != next) {
        setState(() => _loginMessage = '两次输入的新密码不一致。');
        return;
      }
      await _session.upgradeAccountPassword(
        username,
        current,
        next,
        code: verification.isEmpty ? null : verification,
      );
      if (!mounted) return;
      _password.clear();
      _code.clear();
      _setupRequired = false;
      _verificationRequired = false;
      _loginMessage = '密码已升级，请使用新密码登录。';
    } on AstrBotApiException catch (error) {
      if (!mounted) return;
      _loginMessage = error.problem.message;
      if (error.problem == AstrBotApiProblem.verificationRequired)
        _verificationRequired = true;
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) {
      final repository = _session.overviewRepository;
      final state = repository.state;
      if (!_session.authenticated &&
          (state.data == null || (_session.online && !_session.restoring))) {
        return _loginPage();
      }
      final workbench = _session.authenticated
          ? _session.pluginWorkbench
          : null;
      return OverviewPage(
        repository: repository,
        instanceLabel: _session.profile.displayName,
        offlineStatus: _offlineStatus,
        onOpenMore: () => DashboardTab.more.select(context),
        workbench: workbench,
        pluginsSection: workbench == null
            ? null
            : PluginFavoritesSection(
                workbench: workbench,
                onOpenPage: (_, id) =>
                    widget.onOpenPluginView?.call(id.plugin, id.name),
                onBrowse: () => openLivePluginWorkbench(
                  context,
                  _session,
                  onOpenPluginView: widget.onOpenPluginView,
                  onOpenWebUi: widget.onOpenWebUi,
                ),
              ),
        onRefreshProfiles: () => setState(() => _profileRefresh++),
        profileSection: _session.authenticated
            ? OverviewProfileModels(
                repository: _profileModels ??= LiveProfileModelsRepository(
                  LiveCoreManagementRepository(_session.scopedSdk()),
                ),
                online: _session.verifiedChannel != null,
                refresh: _profileRefresh,
                onOpenProfiles: _session.verifiedChannel == null
                    ? null
                    : () async {
                        await openLiveResource(
                          context,
                          _session,
                          LiveResource.profiles,
                        );
                        if (mounted) setState(() => _profileRefresh++);
                      },
              )
            : null,
        onOpenLogs: _session.authenticated
            ? () => openLiveLogs(context, _session)
            : null,
        onOpenTraces: _session.authenticated
            ? () => openLiveResource(context, _session, LiveResource.traces)
            : null,
        onOpenStatistics: _session.authenticated
            ? () => _openStatistics(context)
            : null,
        onOpenTrend: state.online
            ? (metric) => _openTrend(context, metric)
            : null,
        onOpenService: _session.authenticated
            ? (category) => openLiveResource(
                context,
                _session,
                LiveResource.service(category),
                onOpenPluginView: widget.onOpenPluginView,
              )
            : null,
        extraSections: [
          if (state.refreshing || _session.restoring)
            const Center(child: CupertinoActivityIndicator()),
          if (state.problem case final problem?)
            DashboardFailure(
              AstrBotApiException(problem),
              onRetry: () => repository.refresh(force: true),
            )
          else if (_session.authProblem case final problem?)
            DashboardFailure(
              AstrBotApiException(problem),
              onRetry: _session.online ? _session.retryRestore : null,
            ),
          if (state.cacheFailed)
            const PreviewSection(rows: [PreviewRow(label: '本机缓存不可用')]),
          if (!_session.online)
            PreviewSection(
              rows: [
                PreviewRow(label: '查看连接状态', onTap: widget.onOpenConnection),
              ],
            ),
        ],
      );
    },
  );

  Future<void> _openTrend(BuildContext context, ActivityMetric metric) =>
      pushPreviewPage(
        context,
        title: metric.trendTitle,
        builder: (_) =>
            LiveActivityTrendPage(session: _session, metric: metric),
      );

  Future<void> _openStatistics(BuildContext context) => pushPreviewPage(
    context,
    title: '统计',
    builder: (context) => PreviewPage(
      title: '统计',
      sections: [
        PreviewSection(
          rows: [
            for (final metric in ActivityMetric.values)
              PreviewRow(
                label: metric.trendTitle,
                onTap: () => _openTrend(context, metric),
              ),
          ],
        ),
      ],
    ),
  );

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
            if (_verificationRequired) _field('动态验证码或恢复码', _code, secret: true),
            PreviewRow(label: '登录', onTap: _signingIn ? null : _signIn),
            PreviewRow(
              label: '初始化面板账号',
              onTap: _signingIn ? null : _initializeAccount,
            ),
            if (_setupRequired)
              PreviewRow(
                label: '升级已有账号密码',
                onTap: _signingIn ? null : _upgradePassword,
              ),
          ],
        )
      else
        PreviewStatusCard(
          status: _offlineStatus,
          color: CupertinoColors.systemRed,
          detail: _session.profile.endpointLabel,
        ),
      if (_signingIn) const Center(child: CupertinoActivityIndicator()),
      if (_session.overviewRepository.state.cacheFailed)
        const PreviewSection(rows: [PreviewRow(label: '本机缓存不可用')]),
      if (_session.cacheCleanupFailed)
        PreviewSection(
          rows: [
            PreviewRow(label: AstrBotApiProblem.cacheStorage.message),
            PreviewRow(label: '重试清除缓存', onTap: _retryCacheCleanup),
          ],
        ),
      if ((_loginMessage ?? _session.authProblem?.message)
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
            PreviewRow(label: '重新连接', onTap: _session.connection.retry),
          if (!_session.online)
            PreviewRow(label: '查看连接状态', onTap: widget.onOpenConnection),
          PreviewRow(
            label: '打开 WebUI',
            onTap: _session.online && _session.profile.canOpenWebUi
                ? widget.onOpenWebUi
                : null,
          ),
        ],
      ),
    ],
  );

  Future<void> _retryCacheCleanup() async {
    try {
      await _session.signOut();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool secret = false,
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
        enableSuggestions: !secret,
        enableIMEPersonalizedLearning: !secret,
        textInputAction: inputAction,
        onSubmitted: inputAction == TextInputAction.done
            ? (_) => _signIn()
            : null,
        padding: const EdgeInsets.all(12),
      ),
    ),
  );
}
