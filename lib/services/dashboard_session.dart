// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api/astrbot_api.dart';
import '../core/api/dashboard_network.dart';
import '../data/conversations/chat_drafts.dart';
import '../data/conversations/chat_communication_repository.dart';
import '../data/conversations/chat_files_repository.dart';
import '../data/conversations/chat_private_cache.dart';
import '../data/conversations/chat_records_repository.dart';
import '../data/conversations/live_chat_repository.dart';
import '../data/local/dashboard_database.dart';
import '../data/management/live_plugin_management_repository.dart';
import '../data/management/plugin_workbench.dart';
import '../data/overview/live_overview_repository.dart';
import '../data/overview/overview_repository.dart';
import '../models/connection_profile.dart';
import 'connection_controller.dart';
import 'dashboard_auth.dart';

class DashboardSession extends ChangeNotifier {
  DashboardSession(
    this.connection,
    DashboardNetwork network,
    this.profile,
    this._database, {
    ChatDrafts? drafts,
    Future<void> Function()? clearEmbeddedWebUi,
  }) : _drafts = drafts ?? ChatDrafts(),
       _clearEmbeddedWebUi = profile.usesSsh ? clearEmbeddedWebUi : null,
       _auth = DashboardAuth(connection.store, network, profile.instanceId) {
    _api = AstrBotApi(network, _auth);
    pluginWorkbench = PluginWorkbench(
      read: (scope) =>
          connection.store.readDashboardHome(scope.instanceId, scope.accountId),
      write: (scope, value) => connection.store.writeDashboardHome(
        scope.instanceId,
        scope.accountId,
        value,
      ),
    );
    _chatCache = ChatPrivateCache(_database, connection.store);
    chat = LiveChatRepository(() => api.verifiedSdk, _chatCache);
    chatRecords = ChatRecordsRepository(() => api.verifiedSdk);
    chatFiles = ChatFilesRepository(() => api.verifiedSdk);
    chatCommunication = ChatCommunicationRepository(() => api.verifiedSdk);
    _overview = LiveOverviewRepository(_database, () => api.fetchOverview());
    _overview.addListener(notifyListeners);
    _auth.addListener(_changed);
    connection.addListener(_changed);
    unawaited(
      _auth.restore(
        sshEndpoint: profile.usesSsh ? profile.sshPinKey : null,
        directTrust: profile.directTrust,
      ),
    );
  }

  final ConnectionController connection;
  final ConnectionProfile profile;
  final DashboardAuth _auth;
  final DashboardDatabase _database;
  late final AstrBotApi _api;
  late final LiveOverviewRepository _overview;
  late final LiveChatRepository chat;
  late final PluginWorkbench pluginWorkbench;
  late final ChatPrivateCache _chatCache;
  late final ChatRecordsRepository chatRecords;
  late final ChatFilesRepository chatFiles;
  late final ChatCommunicationRepository chatCommunication;
  final ChatDrafts _drafts;
  final Future<void> Function()? _clearEmbeddedWebUi;
  ({String username, String hostPin})? _webUiIdentity;
  AccountScope? _scope;
  int _scopeGeneration = 0;
  bool _wasAuthenticated = false;
  bool _disposed = false;
  Future<void>? _signOutInProgress;
  bool _cacheCleanupFailed = false;
  bool _foregroundReady = true;
  int _foregroundRevision = 0;
  ConnectionChannel? _syncChannel;
  int _syncGeneration = 0;

  bool get cacheCleanupFailed => _cacheCleanupFailed;
  int get accountGeneration => _scopeGeneration;
  int _selectedTab = 0;

  int get selectedTab => _selectedTab;

  void selectTab(int index) {
    if (_scope == null) return;
    _selectedTab = index;
  }

  String readChatDraft(String conversationId) =>
      authenticated && _scope != null ? _drafts.read(conversationId) : '';

  void writeChatDraft(String conversationId, String text) {
    if (authenticated && _scope != null) _drafts.write(conversationId, text);
  }

  ConnectionChannel? get _channel {
    final channel = connection.channel;
    return channel?.instanceId == profile.instanceId ? channel : null;
  }

  bool get online => !_disposed && _foregroundReady && _channel != null;
  bool get authenticated => !connection.trustBlocked && _auth.authenticated;
  ConnectionChannel? get verifiedChannel =>
      online && authenticated && _auth.verifiedOnChannel ? _channel : null;
  int? get refreshLease => _syncChannel == null ? null : _syncGeneration;

  bool get restoring => _auth.restoring || _signOutInProgress != null;
  bool get canRetryRestore =>
      !restoring &&
      _auth.problem != null &&
      (_auth.hasSavedSession ||
          _auth.problem == AstrBotApiProblem.credentialStorage);
  bool get pendingCredentialRemoval => _auth.deletionPending;
  String? get username => _auth.username;
  AstrBotApiProblem? get authProblem => _auth.problem;
  OverviewRepository get overviewRepository => _overview;
  OverviewData? get overview => _overview.state.data;

  AstrBotApi get api {
    if (!online) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    if (!authenticated) {
      throw const AstrBotApiException(AstrBotApiProblem.expired);
    }
    if (verifiedChannel == null) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    return _api;
  }

  AstrBotSdk Function() scopedSdk() {
    final generation = _scopeGeneration;
    return () {
      if (_disposed ||
          _scope == null ||
          _scopeGeneration != generation ||
          !authenticated) {
        throw const AstrBotApiException(AstrBotApiProblem.expired);
      }
      return api.verifiedSdk;
    };
  }

  void _changed() {
    final account = _auth.cacheIdentity;
    final previous = _webUiIdentity;
    _webUiIdentity = account;
    // Restoring the saved identity at launch keeps that account's website
    // session. An interactive sign-in or loss of an identity resets it.
    if (previous != account &&
        (previous != null || _auth.authenticated) &&
        _signOutInProgress == null) {
      unawaited(_clearEmbeddedWebUi?.call());
    }
    final identity = connection.trustBlocked ? null : account;
    final scope = identity == null
        ? null
        : accountScope(profile.instanceId, identity.username, identity.hostPin);
    if (_scope != scope || (_wasAuthenticated && !authenticated)) {
      _scopeGeneration++;
      chat.clearPending();
      _selectedTab = 0;
    }
    if (scope != null) {
      _drafts.bindAccount(scope.accountId);
    } else if (!_auth.restoring) {
      _drafts.clear();
    }
    _scope = scope;
    final channel = verifiedChannel;
    if (_syncChannel != channel) {
      _syncChannel = channel;
      _syncGeneration++;
    }
    _chatCache.bind(authenticated ? scope : null, channel);
    _wasAuthenticated = authenticated;
    pluginWorkbench.bind(
      authenticated ? scope : null,
      refreshLease,
      LivePluginManagementRepository(scopedSdk()).discoverPages,
    );
    _overview.bind(scope, channel: channel);
    notifyListeners();
  }

  Future<void> signIn(String name, String password, {String? code}) =>
      restoring ? Future.value() : _auth.signIn(name, password, code: code);

  Future<void> initializeAccount(
    String name,
    String password,
    String confirmation,
  ) => restoring
      ? Future.value()
      : _auth.signIn(name, password, setupConfirmation: confirmation);

  Future<void> upgradeAccountPassword(
    String name,
    String current,
    String next, {
    String? code,
  }) => _auth.upgradePassword(name, current, next, code: code);

  Future<void> signOutFromSettings() => _signOut(notifyServer: true);

  Future<void> signOut() => _signOut(notifyServer: false);

  Future<void> _signOut({required bool notifyServer}) => _signOutInProgress ??=
      Future<void>.microtask(() => _clearSession(notifyServer: notifyServer))
          .whenComplete(() {
            _signOutInProgress = null;
            if (!_disposed) notifyListeners();
          });

  Future<void> _clearSession({required bool notifyServer}) async {
    final website = _clearEmbeddedWebUi?.call();
    try {
      if (notifyServer) await _auth.notifyLogout();
    } on AstrBotApiException {
      // Local sign-out also works if the verified connection has gone away.
    } finally {
      // Auth invalidation is synchronous, so an in-flight read loses its lease
      // before cache removal starts. Clean each store even if another fails.
      _drafts.clear();
      final credentials = _auth.signOut();
      await Future.wait([credentials, _clearCache(), ?website]);
    }
  }

  Future<void> _clearCache() async {
    try {
      await _database.clearInstance(profile.instanceId);
      _cacheCleanupFailed = false;
    } catch (_) {
      _cacheCleanupFailed = true;
      throw const AstrBotApiException(AstrBotApiProblem.cacheStorage);
    }
  }

  Future<void> revalidate() async {
    await _auth.revalidate();
    if (!_disposed) await _overview.refresh();
  }

  void suspend() {
    _foregroundRevision++;
    _foregroundReady = false;
    _changed();
  }

  Future<void> resume(Future<void> connectionReady) async {
    final revision = ++_foregroundRevision;
    await connectionReady;
    if (_disposed || _foregroundRevision != revision) return;
    await _auth.revalidate();
    if (_disposed || _foregroundRevision != revision) return;
    _foregroundReady = true;
    _changed();
  }

  Future<void> retryRestore() => _auth.hasSavedSession
      ? revalidate()
      : _auth.retryStorage(
          sshEndpoint: profile.usesSsh ? profile.sshPinKey : null,
          directTrust: profile.directTrust,
        );

  @override
  void dispose() {
    _disposed = true;
    chat.clearPending();
    _chatCache.bind(null, null);
    connection.removeListener(_changed);
    _auth.removeListener(_changed);
    _auth.dispose();
    pluginWorkbench.dispose();
    _overview.dispose();
    super.dispose();
  }
}
