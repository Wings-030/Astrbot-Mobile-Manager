// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'demo_account.dart';
import 'demo_data.dart';

typedef DemoServer = ({
  String label,
  String host,
  int port,
  String user,
  String authentication,
});
typedef DemoSystemConfig = ({
  String label,
  String level,
  int workers,
  bool firstNotice,
});
typedef DemoNetworkConfig = ({String mirror, String proxy});

enum DemoConnectionStep {
  idle('已断开'),
  verifying('正在验证连接'),
  fingerprint('等待确认指纹'),
  rejected('已拒绝主机指纹'),
  failed('连接测试超时'),
  connected('已连接'),
  restarting('正在重启');

  const DemoConnectionStep(this.label);
  final String label;
}

enum DemoMaintenanceKind {
  backup('创建备份'),
  upload('上传样例备份'),
  download('下载备份'),
  restore('恢复备份'),
  core('核心更新'),
  dashboard('面板更新'),
  dependency('安装样例依赖'),
  restart('重启服务');

  const DemoMaintenanceKind(this.label);
  final String label;
}

enum DemoTaskState { running, completed, failed, canceled }

enum DemoStorageArea {
  logs('历史日志'),
  cache('缓存'),
  backups('备份档案');

  const DemoStorageArea(this.label);
  final String label;
}

typedef DemoBackup = ({
  int id,
  String label,
  DateTime at,
  int size,
  bool valid,
  DemoSystemConfig config,
});

class DemoMaintenanceTask {
  DemoMaintenanceTask(this.kind, this.target);
  final DemoMaintenanceKind kind;
  final String target;
  int _progress = 0;
  DemoTaskState _state = DemoTaskState.running;
  int get progress => _progress;
  DemoTaskState get state => _state;
}

class DemoSettingsStore extends ChangeNotifier {
  DemoSettingsStore({
    required this.onConnectionChanged,
    required this.onRestarted,
    required this.now,
    required this.onLogCleanup,
  });

  static const defaultServer = (
    label: '香港样例服务器',
    host: 'demo.example.invalid',
    port: 22,
    user: 'demo',
    authentication: '样例密钥',
  );
  static const defaultSystem = (
    label: 'AstrBot',
    level: 'INFO',
    workers: 2,
    firstNotice: true,
  );
  static const defaultNetwork = (mirror: '默认镜像', proxy: '默认代理');
  static const mirrorOptions = ['默认镜像', '备用镜像'];
  static const proxyOptions = ['默认代理', '备用代理', '直连'];
  static const coreReleases = ['4.23.1', '4.23.0'];
  static const dashboardReleases = ['4.23.1', '4.23.0'];
  static const recoveryToken = 'DEMO-RESTART';
  static const uploadedBackup = '上传的演示备份';
  static const damagedBackup = '校验失败的演示备份';
  static const stepInterval = Duration(milliseconds: 520);
  static const connectionDelay = Duration(milliseconds: 420);

  final ValueChanged<bool> onConnectionChanged;
  final VoidCallback onRestarted;
  final DateTime Function() now;
  final VoidCallback onLogCleanup;
  final account = DemoAccount();

  DemoServer? _server;
  DemoSystemConfig _system = defaultSystem;
  DemoNetworkConfig _network = defaultNetwork;
  DemoConnectionStep _connection = DemoConnectionStep.idle;
  String? _trustedHost;
  bool _manualConnection = false;
  bool _noticeRead = false;
  bool _recoveryPending = false;
  String _coreVersion = '4.22.0';
  String _dashboardVersion = '4.22.0';
  String? _mirrorResult;
  String? _proxyResult;
  int _nextBackup = 1;

  Timer? _connectionTimer;
  Timer? _taskTimer;
  final _backups = <int, DemoBackup>{};
  final _tasks = <DemoMaintenanceKind, DemoMaintenanceTask>{};
  final _installed = <String>{};
  final _storage = <DemoStorageArea, int>{};

  DemoServer? get server => _server;
  DemoSystemConfig get system => _system;
  DemoNetworkConfig get network => _network;
  DemoConnectionStep get connection => _connection;
  bool get connected => _connection == DemoConnectionStep.connected;
  bool get manualConnection => _manualConnection;
  bool get noticeRead => _noticeRead;
  bool get recoveryPending => _recoveryPending;
  String get coreVersion => _coreVersion;
  String get dashboardVersion => _dashboardVersion;
  String? get mirrorResult => _mirrorResult;
  String? get proxyResult => _proxyResult;
  String get fingerprint => _server?.host == defaultServer.host
      ? 'SHA256:DemoHK24gN8K2fR0x'
      : 'SHA256:DemoAlt71qW4eT9bM';
  String get _hostKey => '${_server?.host}:${_server?.port}';
  bool get connectionBusy =>
      _connection == DemoConnectionStep.verifying ||
      _connection == DemoConnectionStep.fingerprint ||
      _connection == DemoConnectionStep.restarting;

  Iterable<DemoBackup> get backups => _backups.values.toList().reversed;
  Iterable<String> get installed => Set.unmodifiable(_installed);
  bool get taskBusy => _taskTimer?.isActive ?? false;
  DemoBackup? backup(int id) => _backups[id];
  DemoMaintenanceTask? task(DemoMaintenanceKind kind) => _tasks[kind];

  void reset(DemoScenario scenario, {required bool connected}) {
    _connectionTimer?.cancel();
    _taskTimer?.cancel();
    _manualConnection = false;
    _server = scenario == DemoScenario.empty ? null : defaultServer;
    _connection = connected && _server != null
        ? DemoConnectionStep.connected
        : DemoConnectionStep.idle;
    _trustedHost = _server == null ? null : _hostKey;
    _system = defaultSystem;
    _network = defaultNetwork;
    _noticeRead = false;
    _recoveryPending = false;
    _coreVersion = '4.22.0';
    _dashboardVersion = '4.22.0';
    _mirrorResult = null;
    _proxyResult = null;
    _backups.clear();
    _tasks.clear();
    _installed.clear();
    _storage
      ..clear()
      ..addAll({DemoStorageArea.logs: 96, DemoStorageArea.cache: 184});
    account.reset();
    if (scenario != DemoScenario.empty) {
      _addBackup(
        '初始配置快照',
        defaultSystem,
        24,
        now().subtract(const Duration(days: 1)),
      );
    }
    notifyListeners();
  }

  void syncTimelineConnection(bool connected) {
    if (_manualConnection || _server == null) return;
    _connection = connected
        ? DemoConnectionStep.connected
        : DemoConnectionStep.idle;
    notifyListeners();
  }

  void saveServer(DemoServer value) {
    if (connection == DemoConnectionStep.restarting) return;
    _connectionTimer?.cancel();
    final previous = _hostKey;
    _server = value;
    if (previous != _hostKey) _trustedHost = null;
    _setConnection(DemoConnectionStep.idle);
  }

  void testConnection({bool simulateTimeout = false}) {
    if (_server == null || connectionBusy) return;
    _setConnection(DemoConnectionStep.verifying);
    _connectionTimer = Timer(connectionDelay, () {
      if (simulateTimeout) {
        _setConnection(DemoConnectionStep.failed);
      } else if (_trustedHost == _hostKey) {
        _setConnection(DemoConnectionStep.connected);
      } else {
        _setConnection(DemoConnectionStep.fingerprint);
      }
    });
  }

  void confirmFingerprint(bool accept) {
    if (connection != DemoConnectionStep.fingerprint) return;
    if (accept) _trustedHost = _hostKey;
    _setConnection(
      accept ? DemoConnectionStep.connected : DemoConnectionStep.rejected,
    );
  }

  void disconnect() {
    if (connection == DemoConnectionStep.restarting) return;
    _connectionTimer?.cancel();
    _setConnection(DemoConnectionStep.idle);
  }

  void clearServer() {
    if (connection == DemoConnectionStep.restarting) return;
    _server = null;
    _trustedHost = null;
    disconnect();
  }

  void forgetFingerprint() {
    if (connection == DemoConnectionStep.restarting) return;
    _trustedHost = null;
    disconnect();
  }

  void _setConnection(DemoConnectionStep value) {
    _manualConnection = true;
    _connection = value;
    onConnectionChanged(connected);
    notifyListeners();
  }

  void acknowledgeNotice() {
    if (noticeRead) return;
    _noticeRead = true;
    notifyListeners();
  }

  void saveSystem(DemoSystemConfig value) {
    _system = value;
    notifyListeners();
  }

  void chooseNetwork({String? mirror, String? proxy}) {
    if (mirror != null && mirror != network.mirror) {
      _network = (mirror: mirror, proxy: network.proxy);
      _mirrorResult = null;
    }
    if (proxy != null && proxy != network.proxy) {
      _network = (mirror: network.mirror, proxy: proxy);
      _proxyResult = null;
    }
    notifyListeners();
  }

  void probeNetwork({required bool mirror, required bool speed}) {
    final selected = mirror ? network.mirror : network.proxy;
    final failed =
        selected == (mirror ? defaultNetwork.mirror : defaultNetwork.proxy);
    final result = failed
        ? '样例请求超时，可切换来源后重试'
        : speed
        ? '测速完成 · ${mirror ? '8.4' : '12.1'} MB/s'
        : '连接正常 · ${mirror ? 64 : 47} ms';
    if (mirror) {
      _mirrorResult = result;
    } else {
      _proxyResult = result;
    }
    notifyListeners();
  }

  int storageSize(DemoStorageArea area) => area == DemoStorageArea.backups
      ? backups.fold(0, (total, backup) => total + backup.size)
      : (_storage[area] ?? 0);

  void cleanup(DemoStorageArea area) {
    if (area == DemoStorageArea.backups || storageSize(area) <= 0) return;
    _storage[area] = 0;
    if (area == DemoStorageArea.logs) onLogCleanup();
    notifyListeners();
  }

  bool nameInUse(String name, {int? exceptId}) =>
      backups.any((item) => item.id != exceptId && item.label == name.trim());

  void createBackup(String name) {
    final label = name.trim();
    if (label.isEmpty || nameInUse(label)) return;
    final snapshot = system;
    _run(
      DemoMaintenanceKind.backup,
      label,
      finish: () => _addBackup(label, snapshot, 24, now()),
    );
  }

  void uploadBackup({bool invalid = false}) {
    final label = invalid ? damagedBackup : uploadedBackup;
    if (nameInUse(label)) return;
    const sample = (
      label: '演示备份实例',
      level: 'DEBUG',
      workers: 3,
      firstNotice: false,
    );
    _run(
      DemoMaintenanceKind.upload,
      label,
      finish: () => _addBackup(label, sample, 16, now(), valid: !invalid),
    );
  }

  void _addBackup(
    String label,
    DemoSystemConfig config,
    int size,
    DateTime at, {
    bool valid = true,
  }) {
    final id = _nextBackup++;
    _backups[id] = (
      id: id,
      label: label,
      at: at,
      size: size,
      config: config,
      valid: valid,
    );
  }

  bool renameBackup(int id, String name) {
    final backup = _backups[id];
    final label = name.trim();
    if (backup == null || label.isEmpty || nameInUse(label, exceptId: id)) {
      return false;
    }
    _backups[id] = (
      id: id,
      label: label,
      at: backup.at,
      size: backup.size,
      valid: backup.valid,
      config: backup.config,
    );
    notifyListeners();
    return true;
  }

  void removeBackup(int id) {
    if (_backups.remove(id) != null) notifyListeners();
  }

  void restoreBackup(int id) {
    final backup = _backups[id];
    if (backup != null && backup.valid) {
      _run(
        DemoMaintenanceKind.restore,
        backup.label,
        finish: () => _system = backup.config,
      );
    }
  }

  void downloadBackup(int id) {
    final backup = _backups[id];
    if (backup == null) return;
    _run(DemoMaintenanceKind.download, backup.label);
  }

  void installUpdate(
    DemoMaintenanceKind kind,
    String version, {
    bool retry = false,
  }) {
    final allowed = switch (kind) {
      DemoMaintenanceKind.core =>
        coreReleases.contains(version) && version != coreVersion,
      DemoMaintenanceKind.dashboard =>
        dashboardReleases.contains(version) && version != dashboardVersion,
      _ => false,
    };
    if (!allowed) return;
    _run(
      kind,
      version,
      fail: !retry,
      finish: () {
        if (kind == DemoMaintenanceKind.core) {
          _coreVersion = version;
          _recoveryPending = true;
        } else {
          _dashboardVersion = version;
        }
      },
    );
  }

  void installDependency(String package) {
    if (package.trim().isEmpty || _installed.contains(package.trim())) return;
    _run(
      DemoMaintenanceKind.dependency,
      package.trim(),
      finish: () => _installed.add(package.trim()),
    );
  }

  void restart() {
    if (!connected || taskBusy) return;
    _restart();
  }

  void _restart() {
    _connectionTimer?.cancel();
    _setConnection(DemoConnectionStep.restarting);
    _run(
      DemoMaintenanceKind.restart,
      _server!.label,
      finish: () {
        _recoveryPending = false;
        onRestarted();
        _setConnection(DemoConnectionStep.connected);
      },
    );
  }

  String? recoverUpgrade(String token) {
    if (!_recoveryPending || taskBusy || _server == null) return '当前没有可恢复的升级';
    if (_trustedHost != _hostKey) return '请先验证当前服务器指纹';
    if (token.trim().toUpperCase() != recoveryToken) return '样例恢复令牌错误';
    _restart();
    return null;
  }

  void cancelUpload() {
    final upload = _tasks[DemoMaintenanceKind.upload];
    if (upload?.state != DemoTaskState.running) return;
    _taskTimer?.cancel();
    upload!._state = DemoTaskState.canceled;
    notifyListeners();
  }

  void _run(
    DemoMaintenanceKind kind,
    String target, {
    bool fail = false,
    VoidCallback? finish,
  }) {
    if (taskBusy) return;
    final task = DemoMaintenanceTask(kind, target);
    _tasks[kind] = task;
    _taskTimer = Timer.periodic(stepInterval, (timer) {
      task._progress += 25;
      if (fail && task.progress == 50) {
        timer.cancel();
        task._state = DemoTaskState.failed;
      } else if (task.progress == 100) {
        timer.cancel();
        task._state = DemoTaskState.completed;
        finish?.call();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _connectionTimer?.cancel();
    _taskTimer?.cancel();
    account.dispose();
    super.dispose();
  }
}
