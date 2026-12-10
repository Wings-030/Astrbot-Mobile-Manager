// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/api/dashboard_network.dart';
import 'core/ssh/ssh_connector.dart';
import 'core/storage/connection_store.dart';
import 'data/conversations/chat_drafts.dart';
import 'data/local/dashboard_database.dart';
import 'data/overview/diagnostic_archive.dart';
import 'mobile_ui/components/preview_page.dart';
import 'mobile_ui/components/preview_style.dart';
import 'mobile_ui/connected/live_dashboard.dart';
import 'models/connection_profile.dart';
import 'screens/connection/connection_screen.dart';
import 'screens/connection/connection_status.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/webui/webui_isolation.dart';
import 'screens/webui/webui_screen.dart';
import 'services/connection_controller.dart';
import 'services/dashboard_session.dart';

class AstrBotMobileApp extends StatefulWidget {
  const AstrBotMobileApp({super.key, required this.store});

  final ConnectionStore store;

  @override
  State<AstrBotMobileApp> createState() => _AstrBotMobileAppState();
}

class _AstrBotMobileAppState extends State<AstrBotMobileApp> {
  static const _themeKey = 'ui.theme';
  static const _reduceTransparencyKey = 'ui.reduceTransparency';

  PreviewTheme? _theme;
  bool? _reduceTransparency;
  Future<void> _appearanceWrites = Future<void>.value();

  void _setTheme(PreviewTheme theme) {
    setState(() => _theme = theme);
    _saveAppearance(
      (preferences) => preferences.setString(_themeKey, theme.name),
    );
  }

  void _setReduceTransparency(bool value) {
    setState(() => _reduceTransparency = value);
    _saveAppearance(
      (preferences) => preferences.setBool(_reduceTransparencyKey, value),
    );
  }

  void _saveAppearance(Future<void> Function(SharedPreferencesAsync) save) {
    final preferences = widget.store.preferences;
    _appearanceWrites = _appearanceWrites
        .then((_) => save(preferences))
        .then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  @override
  void initState() {
    super.initState();
    unawaited(_restoreAppearance());
    unawaited(pruneDiagnosticArchives());
  }

  Future<void> _restoreAppearance() async {
    try {
      final saved = await widget.store.preferences.getAll(
        allowList: {_themeKey, _reduceTransparencyKey},
      );
      if (!mounted) return;
      setState(() {
        _theme ??= PreviewTheme.values.asNameMap()[saved[_themeKey]];
        _reduceTransparency ??= saved[_reduceTransparencyKey] == true;
      });
    } catch (_) {
      // Keep the current appearance if local preferences cannot be read.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _theme ?? PreviewTheme.system;
    final reduceTransparency = _reduceTransparency ?? false;
    return MaterialApp(
      title: 'Astrbot',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.light),
      darkTheme: ThemeData(brightness: Brightness.dark),
      themeMode: ThemeMode.values.byName(theme.name),
      localizationsDelegates: const [
        cupertino.GlobalCupertinoLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      locale: const Locale('zh', 'CN'),
      builder: (context, child) => cupertino.CupertinoTheme(
        data: cupertino.CupertinoThemeData(brightness: theme.brightness),
        child: Builder(
          builder: (context) => DefaultTextStyle(
            style: cupertino.CupertinoTheme.of(context).textTheme.textStyle,
            child: PreviewChrome(
              bottomInset: MediaQuery.paddingOf(context).bottom,
              theme: theme,
              glassMode: GlassMode.automatic,
              reduceTransparency: reduceTransparency,
              systemReduceTransparency: false,
              highContrast: MediaQuery.highContrastOf(context),
              child: child!,
            ),
          ),
        ),
      ),
      home: _ManagerHome(
        store: widget.store,
        theme: theme,
        reduceTransparency: reduceTransparency,
        onTheme: _setTheme,
        onReduceTransparency: _setReduceTransparency,
      ),
    );
  }
}

class _ManagerHome extends StatefulWidget {
  const _ManagerHome({
    required this.store,
    required this.theme,
    required this.reduceTransparency,
    required this.onTheme,
    required this.onReduceTransparency,
  });

  final ConnectionStore store;
  final PreviewTheme theme;
  final bool reduceTransparency;
  final ValueChanged<PreviewTheme> onTheme;
  final ValueChanged<bool> onReduceTransparency;

  @override
  State<_ManagerHome> createState() => _ManagerHomeState();
}

class _ManagerHomeState extends State<_ManagerHome> {
  static const _webUiCleanupPendingKey = 'webui.cleanupPending';

  late final ConnectionController _connection;
  late final DashboardNetwork _network;
  final _database = DashboardDatabase.live();
  late final AppLifecycleListener _lifecycle;
  final _refresh = ValueNotifier(0);
  final _servers = ValueNotifier<SavedServers>((profiles: [], active: null));
  final _drafts = <String, ChatDrafts>{};
  late final _webUiIsolation = WebUiIsolation(
    unmount: _unmountWebUi,
    clearWebsiteData: WebUiScreen.clearWebsiteData,
    readPending: () async =>
        await widget.store.preferences.getBool(_webUiCleanupPendingKey) ??
        false,
    writePending: (pending) =>
        widget.store.preferences.setBool(_webUiCleanupPendingKey, pending),
  );
  DashboardSession? _dashboard;
  bool _starting = true;
  bool _startupError = false;
  bool _changing = false;
  bool _cleaning = false;
  bool _showWebUi = false;
  bool _webUiOpened = false;
  ({int revision, String fragment})? _webUiEntry;

  ConnectionProfile? get _profile => _servers.value.active;

  @override
  void initState() {
    super.initState();
    _connection = ConnectionController(
      widget.store,
      SshConnector(widget.store),
    );
    _network = DashboardNetwork(_connection);
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_resume()),
      onHide: _suspend,
    );
    unawaited(_restoreConnection());
  }

  Future<void> _resume() async {
    unawaited(_finishCleanup());
    final ready = _connection.setForeground(true);
    final dashboard = _dashboard;
    if (dashboard != null) {
      await dashboard.resume(ready);
    } else {
      await ready;
    }
  }

  void _suspend() {
    _dashboard?.suspend();
    unawaited(_connection.setForeground(false));
  }

  Future<void> _restoreConnection() async {
    if (!_starting && mounted) setState(() => _starting = true);
    try {
      final saved = await widget.store.readServers();
      if (!mounted) return;
      setState(() {
        _servers.value = saved;
        _starting = false;
        _startupError = false;
        _attachProfile(connect: true);
      });
      unawaited(_finishCleanup());
    } catch (_) {
      if (mounted)
        setState(() {
          _startupError = true;
          _starting = false;
        });
    }
  }

  void _attachProfile({required bool connect}) {
    final profile = _profile;
    if (profile == null) return;
    _dashboard = DashboardSession(
      _connection,
      _network,
      profile,
      _database,
      drafts: _drafts.putIfAbsent(profile.instanceId, ChatDrafts.new),
      clearEmbeddedWebUi: () async {
        await _webUiIsolation.invalidate();
      },
    );
    if (!_connection.foreground) _dashboard?.suspend();
    unawaited(_connection.start(profile, connect: connect));
  }

  Future<void> _stopProfile({required bool clearWebsite}) async {
    final closing = _connection.disconnect(clearSelection: true);
    setState(() {
      _dashboard?.dispose();
      _dashboard = null;
      _resetWebUi();
    });
    final website = clearWebsite ? _webUiIsolation.invalidate() : null;
    await closing;
    if (website != null && !await website) {
      throw StateError('无法清理内嵌 WebUI 登录数据。');
    }
  }

  void _resetWebUi() {
    _showWebUi = false;
    _webUiOpened = false;
    _webUiEntry = null;
  }

  Future<void> _unmountWebUi() async {
    if (!mounted) return;
    if (_webUiOpened) setState(_resetWebUi);
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _update(
    Future<void> Function() change, {
    required bool stopActive,
    required bool clearWebsite,
    required bool connect,
  }) async {
    if (_changing) throw StateError('Server update in progress');
    final wasRequested = _connection.connectionRequested;
    setState(() => _changing = true);
    try {
      if (stopActive) await _stopProfile(clearWebsite: clearWebsite);
      await change();
      final selection = await widget.store.readServers();
      if (!mounted) return;
      setState(() {
        _servers.value = selection;
        if (stopActive || _dashboard == null) _attachProfile(connect: connect);
      });
      await _finishCleanup();
    } catch (_) {
      if (stopActive && mounted && _dashboard == null) {
        final selection = await widget.store.readServers();
        if (mounted)
          setState(() {
            _servers.value = selection;
            _attachProfile(connect: wasRequested);
          });
      }
      rethrow;
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  String _newInstanceId() {
    final random = Random.secure();
    return base64Url.encode(List.generate(18, (_) => random.nextInt(256)));
  }

  Future<void> _save(
    ConnectionProfile draft,
    SshCredentials? credentials, {
    ConnectionProfile? previous,
    required bool connect,
  }) async {
    final sameIdentity = previous?.serverIdentity == draft.serverIdentity;
    final profile = ConnectionProfile.fromJson({
      ...draft.toJson(),
      'id': sameIdentity ? previous?.id : _newInstanceId(),
    });
    final replacingActive =
        previous != null && previous.instanceId == _profile?.instanceId;
    final switchActive = connect || replacingActive;
    await _update(
      () => widget.store.save(
        profile,
        credentials,
        activate: switchActive,
        replacing: previous,
      ),
      stopActive: switchActive,
      clearWebsite: switchActive && _profile?.usesSsh == true && !sameIdentity,
      connect: connect || replacingActive && _connection.connectionRequested,
    );
  }

  Future<void> _select(ConnectionProfile profile) => _update(
    () => widget.store.selectServer(profile.instanceId),
    stopActive: true,
    clearWebsite:
        _profile?.usesSsh == true && _profile?.instanceId != profile.instanceId,
    connect: true,
  );

  Future<void> _purge(ConnectionProfile profile) async {
    _drafts.remove(profile.instanceId)?.clear();
    await Future.wait([
      widget.store.deleteDashboardCredential(profile.instanceId),
      _database.clearInstance(profile.instanceId),
      if (profile.usesSsh) ...[
        widget.store.removePin(profile.sshPinKey),
        widget.store.forgetPort(profile),
      ],
    ]);
  }

  Future<void> _finishCleanup() async {
    if (_cleaning) return;
    _cleaning = true;
    try {
      await widget.store.finishServerCleanup((instanceId) {
        _drafts.remove(instanceId)?.clear();
        return _database.clearInstance(instanceId);
      });
    } catch (_) {
      if (mounted) {
        await _message('有已移除服务器的本机数据尚未清理。应用重新进入前台时会重试。');
      }
    } finally {
      _cleaning = false;
    }
  }

  Future<void> _delete(ConnectionProfile profile) {
    final active = profile.instanceId == _profile?.instanceId;
    return _update(
      () => widget.store.deleteProfile(profile.instanceId),
      stopActive: active,
      clearWebsite: active && profile.usesSsh,
      connect: false,
    );
  }

  Future<void> _resetPin(ConnectionProfile profile) {
    final active = profile.instanceId == _profile?.instanceId;
    return _update(
      () => _purge(profile),
      stopActive: active,
      clearWebsite: active,
      connect: false,
    );
  }

  Future<bool> _edit([ConnectionProfile? previous]) async {
    SshCredentials? credentials;
    if (previous?.usesSsh == true) {
      try {
        credentials = await widget.store.readCredentials(previous!.instanceId);
      } catch (_) {
        // A replacement password or key can recover an unreadable credential.
      }
    }
    if (!mounted) return false;
    var saved = false;
    final connect = _profile == null && previous == null;
    final title = previous == null ? '添加服务器' : '编辑服务器';
    await pushPreviewPage(
      context,
      title: title,
      builder: (pageContext) => ConnectionScreen(
        profile: previous,
        credentials: credentials,
        connectOnSave: connect,
        onSave: (profile, credentials) async {
          await _save(
            profile,
            credentials,
            previous: previous,
            connect: connect,
          );
          saved = true;
          if (pageContext.mounted) Navigator.of(pageContext).pop();
        },
      ),
    );
    return saved;
  }

  void _openEditor() => unawaited(_edit(_profile));

  void _openServers() => unawaited(
    pushPreviewPage(context, title: '服务器', builder: (_) => _serverList()),
  );

  Widget _serverList() => ServerListScreen(
    servers: _servers,
    connection: _connection,
    onTheme: widget.onTheme,
    onAdd: () async {
      final firstActive = _profile == null;
      if (await _edit() && firstActive && mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    },
    onOpen: _openDetails,
  );

  void _openDetails(ConnectionProfile profile) => unawaited(
    pushPreviewPage(
      context,
      title: profile.displayName,
      builder: (pageContext) => ServerDetailsScreen(
        instanceId: profile.instanceId,
        servers: _servers,
        connection: _connection,
        onSelect: (profile) async {
          await _select(profile);
          if (pageContext.mounted) {
            Navigator.of(pageContext).popUntil((route) => route.isFirst);
          }
        },
        onEdit: (profile) async {
          final wasActive = _profile?.instanceId == profile.instanceId;
          if (!await _edit(profile) || !pageContext.mounted) return;
          final navigator = Navigator.of(pageContext);
          if (wasActive && _connection.connectionRequested) {
            navigator.popUntil((route) => route.isFirst);
          } else if (!_servers.value.profiles.any(
            (item) => item.instanceId == profile.instanceId,
          )) {
            navigator.pop();
          }
        },
        onDelete: (profile) async {
          await _delete(profile);
          if (pageContext.mounted) Navigator.of(pageContext).pop();
        },
        onResetPin: _resetPin,
      ),
    ),
  );

  Widget _connectionStatus() => ConnectionStatus(
    controller: _connection,
    onEdit: _openEditor,
    onServers: _openServers,
  );

  void _openConnection() => unawaited(
    pushPreviewPage(
      context,
      title: '连接状态',
      builder: (_) => ListenableBuilder(
        listenable: _connection,
        builder: (_, _) => _connectionStatus(),
      ),
    ),
  );

  Future<void> _message(String message) => cupertino.showCupertinoDialog<void>(
    context: context,
    builder: (context) => cupertino.CupertinoAlertDialog(
      content: Text(message),
      actions: [
        cupertino.CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('好'),
        ),
      ],
    ),
  );

  Future<void> _openWebUi({String? fragment}) async {
    final profile = _profile;
    final channel = _connection.channel;
    if (profile == null || channel == null || _changing) return;
    final dashboard = _dashboard;
    if (fragment != null && dashboard?.verifiedChannel != channel) return;
    if (!profile.canOpenWebUi) {
      await _message('此连接方式仅用于原生面板。WebUI 可通过 SSH 或使用系统受信任证书的 HTTPS 打开。');
      return;
    }
    if (!profile.usesSsh) {
      try {
        final address = fragment == null
            ? channel.address
            : channel.address.replace(fragment: fragment);
        if (await launchUrl(address, mode: LaunchMode.externalApplication)) {
          return;
        }
      } catch (_) {
        // Show the same error for a browser launch failure.
      }
      if (mounted) await _message('无法打开系统浏览器。');
      return;
    }
    if (dashboard == null || dashboard.restoring) return;
    final account = dashboard.accountGeneration;
    final clean = await _webUiIsolation.ensureClean();
    if (!mounted ||
        _changing ||
        !identical(_dashboard, dashboard) ||
        dashboard.restoring ||
        dashboard.accountGeneration != account ||
        _connection.channel != channel ||
        (fragment != null && dashboard.verifiedChannel != channel)) {
      return;
    }
    if (!clean) {
      await _message('无法清理内嵌 WebUI 登录数据。请重试打开。');
      return;
    }
    if (_webUiIsolation.blocked) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (fragment != null) {
        _webUiEntry = (
          revision: (_webUiEntry?.revision ?? 0) + 1,
          fragment: fragment,
        );
      } else {
        _webUiEntry = null;
      }
      _showWebUi = true;
      _webUiOpened = true;
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _dashboard?.dispose();
    _network.dispose();
    _connection.dispose();
    for (final drafts in _drafts.values) {
      drafts.clear();
    }
    _drafts.clear();
    unawaited(_database.close());
    _refresh.dispose();
    _servers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_connection, _dashboard]),
    builder: (context, _) {
      final origin = _connection.uri;
      final dashboard = _dashboard;
      final showCachedDashboard =
          _connection.phase != ConnectionPhase.idle &&
          (dashboard?.overview != null ||
              dashboard?.overviewRepository.state.cacheFailed == true ||
              dashboard?.authenticated == true);
      final showDashboard =
          dashboard != null &&
          !_connection.trustBlocked &&
          (origin != null || showCachedDashboard);
      final keepWebUi =
          _webUiOpened &&
          origin != null &&
          !_connection.trustBlocked &&
          !_webUiIsolation.blocked;
      final showWebUi = showDashboard && keepWebUi && _showWebUi;
      return IndexedStack(
        index: showWebUi ? 1 : (showDashboard ? 0 : 2),
        sizing: StackFit.expand,
        children: [
          if (dashboard != null)
            TickerMode(
              enabled: showDashboard && !showWebUi,
              child: ExcludeFocus(
                excluding: !showDashboard || showWebUi,
                child: LiveDashboard(
                  key: ValueKey(dashboard.profile.instanceId),
                  session: dashboard,
                  theme: widget.theme,
                  reduceTransparency: widget.reduceTransparency,
                  onThemeSelected: widget.onTheme,
                  onReduceTransparencyChanged: widget.onReduceTransparency,
                  onOpenServer: _openServers,
                  onOpenWebUi: () => unawaited(_openWebUi()),
                  onOpenPluginView: (plugin, view) => unawaited(
                    _openWebUi(
                      fragment:
                          '/plugin-view/${Uri.encodeComponent(plugin)}/${Uri.encodeComponent(view)}',
                    ),
                  ),
                  onOpenConnection: _openConnection,
                ),
              ),
            )
          else
            const SizedBox.shrink(),
          if (keepWebUi)
            ExcludeFocus(
              excluding: !showWebUi,
              child: _webUiPage(origin, active: showWebUi),
            )
          else
            const SizedBox.shrink(),
          if (!showDashboard) _onboardingPage() else const SizedBox.shrink(),
        ],
      );
    },
  );

  Widget _webUiPage(Uri origin, {required bool active}) {
    final connected = _connection.phase == ConnectionPhase.connected;
    return cupertino.CupertinoPageScaffold(
      navigationBar: cupertino.CupertinoNavigationBar(
        middle: Text(_webUiEntry == null ? 'AstrBot WebUI' : '插件页面'),
        leading: cupertino.CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => setState(() => _showWebUi = false),
          child: const Text('返回'),
        ),
        trailing: cupertino.CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: connected ? () => _refresh.value++ : null,
          child: const Icon(cupertino.CupertinoIcons.refresh),
        ),
      ),
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                ignoring: !connected,
                child: WebUiScreen(
                  key: ValueKey((_profile?.instanceId, origin)),
                  origin: origin,
                  online: connected,
                  active: active,
                  onClose: () => setState(() => _showWebUi = false),
                  refresh: _refresh,
                  entry: _webUiEntry,
                  onRetire: _webUiIsolation.retire,
                ),
              ),
              if (!connected) _connectionStatus(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _onboardingPage() {
    if (_starting || (_changing && _profile != null && _dashboard == null)) {
      return const cupertino.CupertinoPageScaffold(
        child: Center(child: cupertino.CupertinoActivityIndicator()),
      );
    }
    if (_startupError) {
      return PreviewPage(
        title: '服务器',
        sections: [
          const PreviewStatusCard(
            status: '无法读取本机配置',
            detail: '请检查设备存储后重试。',
            color: cupertino.CupertinoColors.systemRed,
          ),
          cupertino.CupertinoButton.filled(
            onPressed: _restoreConnection,
            child: const Text('重新读取'),
          ),
        ],
      );
    }
    if (_profile != null) return _connectionStatus();
    if (_servers.value.profiles.isNotEmpty) return _serverList();
    return ConnectionScreen(
      trailing: Semantics(
        label: '设置',
        child: cupertino.CupertinoButton(
          key: const ValueKey('server-settings'),
          padding: EdgeInsets.zero,
          onPressed: _openServers,
          child: const Icon(cupertino.CupertinoIcons.gear),
        ),
      ),
      onSave: (profile, credentials) =>
          _save(profile, credentials, connect: true),
    );
  }
}
