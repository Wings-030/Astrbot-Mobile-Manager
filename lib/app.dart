// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/api/dashboard_network.dart';
import 'core/ssh/ssh_connector.dart';
import 'core/storage/connection_store.dart';
import 'data/local/dashboard_database.dart';
import 'mobile_ui/components/preview_style.dart';
import 'mobile_ui/connected/live_dashboard.dart';
import 'models/connection_profile.dart';
import 'screens/connection/connection_screen.dart';
import 'screens/connection/connection_status.dart';
import 'screens/settings/settings_screen.dart';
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
  ThemeMode _theme = ThemeMode.system;

  void _setTheme(ThemeMode theme) {
    setState(() => _theme = theme);
    unawaited(
      widget.store.preferences
          .setString('ui.theme', theme.name)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
  }

  @override
  void initState() {
    super.initState();
    unawaited(_restoreTheme());
  }

  Future<void> _restoreTheme() async {
    try {
      final saved = await widget.store.preferences.getString('ui.theme');
      if (saved != null && mounted) {
        setState(() => _theme = ThemeMode.values.byName(saved));
      }
    } catch (_) {
      // Use the system theme if the preference is unavailable.
    }
  }

  ThemeData _themeData(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff356769),
      brightness: brightness,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Astrbot',
    theme: _themeData(Brightness.light),
    darkTheme: _themeData(Brightness.dark),
    themeMode: _theme,
    home: _ManagerHome(store: widget.store, theme: _theme, onTheme: _setTheme),
  );
}

class _ManagerHome extends StatefulWidget {
  const _ManagerHome({
    required this.store,
    required this.theme,
    required this.onTheme,
  });

  final ConnectionStore store;
  final ThemeMode theme;
  final ValueChanged<ThemeMode> onTheme;

  @override
  State<_ManagerHome> createState() => _ManagerHomeState();
}

class _ManagerHomeState extends State<_ManagerHome> {
  late final ConnectionController _connection;
  late final DashboardNetwork _network;
  final _database = DashboardDatabase.live();
  late final AppLifecycleListener _lifecycle;
  final _refresh = ValueNotifier(0);
  ConnectionProfile? _profile;
  DashboardSession? _dashboard;
  bool _starting = true;
  bool _startupError = false;
  bool _editing = false;
  bool _settingsOpen = false;
  bool _changing = false;
  bool _showWebUi = false;
  bool _webUiOpened = false;
  ({int revision, String fragment})? _webUiEntry;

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

  void _selectProfile(ConnectionProfile? profile) {
    if (_profile?.instanceId != profile?.instanceId) {
      _dashboard?.dispose();
      _dashboard = profile == null
          ? null
          : DashboardSession(_connection, _network, profile, _database);
      if (!_connection.foreground) _dashboard?.suspend();
      _showWebUi = false;
      _webUiOpened = false;
      _webUiEntry = null;
    }
    _profile = profile;
  }

  Future<void> _restoreConnection() async {
    try {
      final saved = await widget.store.readProfile();
      if (!mounted) return;
      setState(() {
        _selectProfile(saved);
        _starting = false;
        _startupError = false;
      });
      if (saved != null) await _connection.start(saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _startupError = true;
          _starting = false;
        });
      }
    }
  }

  Future<void> _save(
    ConnectionProfile profile,
    SshCredentials credentials,
  ) async {
    final previous = _profile;
    if (previous != null && previous.instanceId != profile.instanceId) {
      await _disconnect();
      await _dashboard?.signOut();
      await WebUiScreen.clearWebsiteData();
      await widget.store.forgetPort();
    }
    await widget.store.save(profile, credentials);
    if (!mounted) return;
    setState(() => _selectProfile(profile));
    unawaited(_connection.start(profile));
  }

  Future<void> _edit() async {
    if (_editing || _profile == null) return;
    _editing = true;
    try {
      SshCredentials? credentials;
      try {
        credentials = await widget.store.readCredentials();
      } catch (_) {
        // A failed read can be recovered with replacement credentials.
      }
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (pageContext) => Scaffold(
            appBar: AppBar(title: const Text('编辑服务器')),
            body: ConnectionScreen(
              profile: _profile,
              credentials: credentials,
              onSave: (profile, credentials) async {
                await _save(profile, credentials);
                if (pageContext.mounted) Navigator.of(pageContext).pop();
              },
            ),
          ),
        ),
      );
    } finally {
      _editing = false;
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _clearConnection({required bool erase}) async {
    final profile = _profile;
    if (_changing || profile == null) return;
    _changing = true;
    try {
      final confirmed = erase
          ? await _confirm(
              '清除本机连接数据？',
              '将删除 SSH 配置、凭据、已保存的主机指纹、面板缓存以及原生面板和 WebUI 登录数据。',
            )
          : await _confirm('重置已保存的主机指纹？', '请先向服务器管理员核对新指纹。下次连接时将再次要求确认。');
      if (!confirmed || !mounted) return;
      await _disconnect();
      await _dashboard?.signOut();
      await WebUiScreen.clearWebsiteData();
      await widget.store.forgetPort();
      if (erase) {
        await widget.store.deleteProfile();
        await widget.store.secureStorage.deleteAll();
        if (mounted) setState(() => _selectProfile(null));
      } else {
        await widget.store.removePin(profile.sshEndpoint);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('清除失败。请重试。')));
      }
    } finally {
      _changing = false;
    }
  }

  Future<void> _settings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      final hasProfile = _profile != null;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (settingsContext) => SettingsScreen(
            theme: widget.theme,
            onTheme: widget.onTheme,
            connected: _connection.phase != ConnectionPhase.idle,
            onEdit: !hasProfile
                ? null
                : () {
                    Navigator.of(settingsContext).pop();
                    unawaited(_edit());
                  },
            onDisconnect: () {
              Navigator.of(settingsContext).pop();
              unawaited(_disconnect());
            },
            onForgetKey: !hasProfile
                ? null
                : () {
                    Navigator.of(settingsContext).pop();
                    unawaited(_clearConnection(erase: false));
                  },
            onErase: !hasProfile
                ? null
                : () {
                    Navigator.of(settingsContext).pop();
                    unawaited(_clearConnection(erase: true));
                  },
          ),
        ),
      );
    } finally {
      _settingsOpen = false;
    }
  }

  Future<void> _disconnect() {
    setState(() {
      _showWebUi = false;
      _webUiOpened = false;
      _webUiEntry = null;
    });
    return _connection.disconnect();
  }

  void _openConnection() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ListenableBuilder(
            listenable: _connection,
            builder: (_, _) =>
                _connectionPage(_connection.phase == ConnectionPhase.connected),
          ),
        ),
      ),
    );
  }

  void _switchToWebUi(bool show) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _showWebUi = show;
      if (show) _webUiOpened = true;
    });
  }

  void _openPluginView(String plugin, String view) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _webUiEntry = (
        revision: (_webUiEntry?.revision ?? 0) + 1,
        fragment:
            '/plugin-view/${Uri.encodeComponent(plugin)}/${Uri.encodeComponent(view)}',
      );
      _showWebUi = true;
      _webUiOpened = true;
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _dashboard?.dispose();
    unawaited(_database.close());
    _network.dispose();
    _connection.dispose();
    _refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_connection, _dashboard]),
    builder: (context, _) {
      final connected = _connection.phase == ConnectionPhase.connected;
      final origin = _connection.uri;
      final dashboard = _dashboard;
      final showCachedDashboard =
          _connection.phase != ConnectionPhase.idle &&
          (dashboard?.overview != null ||
              dashboard?.overviewRepository.state.cacheFailed == true ||
              dashboard?.authenticated == true);
      final showDashboard =
          dashboard != null &&
          _connection.hostKey == null &&
          (origin != null || showCachedDashboard);
      final showWebUi = showDashboard && origin != null && _showWebUi;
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
                  theme: PreviewTheme.values.byName(widget.theme.name),
                  onThemeSelected: (theme) =>
                      widget.onTheme(ThemeMode.values.byName(theme.name)),
                  onOpenServer: _settings,
                  onOpenWebUi: () => _switchToWebUi(true),
                  onOpenPluginView: _openPluginView,
                  onOpenConnection: _openConnection,
                ),
              ),
            )
          else
            const SizedBox.shrink(),
          if (_webUiOpened && origin != null && _connection.hostKey == null)
            ExcludeFocus(
              excluding: !showWebUi,
              child: _connectionPage(connected, showWebUi: true),
            )
          else
            const SizedBox.shrink(),
          if (!showDashboard)
            _connectionPage(connected)
          else
            const SizedBox.shrink(),
        ],
      );
    },
  );

  Widget _connectionPage(bool connected, {bool showWebUi = false}) => Scaffold(
    appBar: AppBar(
      toolbarHeight: connected ? 48 : null,
      title: Text(showWebUi ? 'AstrBot WebUI' : 'Astrbot'),
      actions: [
        if (showWebUi)
          IconButton(
            tooltip: '返回实时概览',
            onPressed: () => _switchToWebUi(false),
            icon: const Icon(Icons.dashboard_outlined),
          ),
        if (showWebUi && connected)
          IconButton(
            tooltip: '刷新 WebUI',
            onPressed: () => _refresh.value++,
            icon: const Icon(Icons.refresh),
          ),
        IconButton(
          tooltip: connected ? 'SSH 已连接 · 设置' : '设置',
          onPressed: _settings,
          icon: Icon(connected ? Icons.link : Icons.settings_outlined),
        ),
      ],
    ),
    body: _body(connected, showWebUi: showWebUi),
  );

  Widget _body(bool connected, {required bool showWebUi}) {
    if (_starting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_startupError) {
      return Center(
        child: FilledButton(
          onPressed: _restoreConnection,
          child: const Text('重新读取本机配置'),
        ),
      );
    }
    if (_profile == null) return ConnectionScreen(onSave: _save);
    final origin = _connection.uri;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (showWebUi && origin != null)
          SafeArea(
            top: false,
            child: ExcludeSemantics(
              excluding: !connected,
              child: IgnorePointer(
                ignoring: !connected,
                child: WebUiScreen(
                  key: ValueKey(origin),
                  origin: origin,
                  online: connected,
                  refresh: _refresh,
                  entry: _webUiEntry,
                ),
              ),
            ),
          ),
        if (!connected)
          ConnectionStatus(controller: _connection, onEdit: _edit)
        else if (!showWebUi)
          const Center(child: Text('SSH 已连接')),
      ],
    );
  }
}
