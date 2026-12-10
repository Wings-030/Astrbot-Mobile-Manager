// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../local/dashboard_database.dart';

typedef PluginPageId = ({String plugin, String name});

class PluginPage {
  const PluginPage(this.id, this.title, this.pluginTitle, {this.description});

  final PluginPageId id;
  final String title;
  final String pluginTitle;
  final String? description;

  bool matches(String query) => [
    title,
    pluginTitle,
    id.plugin,
    id.name,
    description,
  ].any((text) => text?.toLowerCase().contains(query) ?? false);
}

typedef PluginFavorite = ({PluginPage page, bool pinned});

enum OverviewModule {
  profiles('配置档案'),
  logs('运行日志'),
  plugins('常用插件'),
  activity('今日活动'),
  metrics('运行数据'),
  services('服务状态');

  const OverviewModule(this.label);
  final String label;
}

typedef OverviewModuleSetting = ({OverviewModule module, bool visible});

class DashboardHomePreferences {
  DashboardHomePreferences({
    List<PluginFavorite> favorites = const [],
    List<OverviewModuleSetting> modules = const [],
  }) : favorites = List.unmodifiable(favorites),
       modules = List.unmodifiable(completeModules(modules));

  final List<PluginFavorite> favorites;
  final List<OverviewModuleSetting> modules;

  static Iterable<OverviewModuleSetting> completeModules(
    List<OverviewModuleSetting> settings,
  ) sync* {
    final seen = <OverviewModule>{};
    for (final setting in settings) {
      if (seen.add(setting.module)) yield setting;
    }
    for (final module in OverviewModule.values) {
      if (seen.add(module)) yield (module: module, visible: true);
    }
  }

  factory DashboardHomePreferences.decode(String? value) {
    if (value == null) return DashboardHomePreferences();
    final json = jsonDecode(value);
    if (json is! Map) {
      throw const FormatException('Invalid dashboard preferences');
    }
    final pinned = <PluginFavorite>[];
    final regular = <PluginFavorite>[];
    final seen = <PluginPageId>{};
    if (json['favorites'] case final List entries) {
      for (final row in entries) {
        if (row
            case {
              'plugin': final String plugin,
              'name': final String name,
              'title': final String title,
              'pluginTitle': final String pluginTitle,
              'pinned': final bool isPinned,
            }
            when plugin.isNotEmpty && name.isNotEmpty) {
          final id = (plugin: plugin, name: name);
          if (seen.add(id)) {
            (isPinned ? pinned : regular).add((
              page: PluginPage(id, title, pluginTitle),
              pinned: isPinned,
            ));
          }
        }
      }
    }
    return DashboardHomePreferences(
      favorites: [...pinned, ...regular],
      modules: [
        if (json['modules'] case final List entries)
          for (final row in entries)
            if (row case {
              'module': final String name,
              'visible': final bool visible,
            })
              if (OverviewModule.values
                      .where((module) => module.name == name)
                      .firstOrNull
                  case final module?)
                (module: module, visible: visible),
      ],
    );
  }

  String encode() => jsonEncode({
    'favorites': [
      for (final favorite in favorites)
        {
          'plugin': favorite.page.id.plugin,
          'name': favorite.page.id.name,
          'title': favorite.page.title,
          'pluginTitle': favorite.page.pluginTitle,
          'pinned': favorite.pinned,
        },
    ],
    'modules': [
      for (final setting in modules)
        {'module': setting.module.name, 'visible': setting.visible},
    ],
  });
}

typedef PluginCatalog = ({
  Set<String> installed,
  Map<PluginPageId, PluginPage> pages,
  Map<String, Object> failures,
});

enum PluginPageAvailability { available, offline, checking, failed, missing }

class PluginWorkbench extends ChangeNotifier {
  PluginWorkbench({
    required Future<String?> Function(AccountScope) read,
    required Future<void> Function(AccountScope, String) write,
  }) : _read = read,
       _write = write;

  final Future<String?> Function(AccountScope) _read;
  final Future<void> Function(AccountScope, String) _write;
  AccountScope? _scope;
  int _identity = 0;
  int _generation = 0;
  int? _lease;
  bool _disposed = false;
  bool _browsed = false;
  bool _valid = false;
  var _preferences = DashboardHomePreferences();
  Future<PluginCatalog?> Function(bool Function())? _discover;
  PluginCatalog? _catalog;
  Future<void>? _refreshing;
  bool _pending = false;
  bool loadingPreferences = false;
  bool preferencesReady = false;
  bool saving = false;
  bool storageFailed = false;
  Object? discoveryFailure;

  bool get online => _lease != null;
  bool get refreshing => online && _refreshing != null;
  bool get hasCatalog => _catalog != null;
  Map<String, Object> get failures => _catalog?.failures ?? const {};
  List<PluginFavorite> get favorites => _preferences.favorites;
  List<OverviewModuleSetting> get modules => _preferences.modules;
  Iterable<PluginPage> get pages => _catalog?.pages.values ?? const [];

  void bind(
    AccountScope? scope,
    int? lease,
    Future<PluginCatalog?> Function(bool Function()) discover,
  ) {
    if (_scope == scope && _lease == lease) return;
    final changedAccount = scope != _scope;
    _scope = scope;
    _lease = lease;
    _discover = discover;
    _generation++;
    _valid = false;
    discoveryFailure = null;
    if (changedAccount) {
      _identity++;
      _catalog = null;
      _browsed = false;
      loadingPreferences = false;
      preferencesReady = false;
      saving = false;
      storageFailed = false;
      _pending = false;
      _preferences = DashboardHomePreferences();
    }
    notifyListeners();
    if (changedAccount) unawaited(loadPreferences());
    unawaited(refreshIfNeeded());
  }

  Future<void> loadPreferences() async {
    final scope = _scope;
    if (scope == null || loadingPreferences || preferencesReady) return;
    final identity = _identity;
    loadingPreferences = true;
    storageFailed = false;
    notifyListeners();
    try {
      final value = DashboardHomePreferences.decode(await _read(scope));
      if (_disposed || identity != _identity) return;
      _preferences = value;
      preferencesReady = true;
    } catch (_) {
      if (_disposed || identity != _identity) return;
      storageFailed = true;
    }
    loadingPreferences = false;
    notifyListeners();
    if (!_valid && discoveryFailure == null) {
      unawaited(refreshIfNeeded());
    }
  }

  Future<void> browse() {
    _browsed = true;
    return _refresh();
  }

  Future<void> refreshIfNeeded() =>
      _browsed || favorites.isNotEmpty ? _refresh() : Future.value();

  void invalidate() {
    _generation++;
    _valid = false;
    discoveryFailure = null;
    if (_browsed || favorites.isNotEmpty) unawaited(_refresh());
  }

  Future<void> _refresh() {
    if (!online || _scope == null || _disposed) return Future.value();
    if (_refreshing case final inFlight?) {
      if (_runningGeneration != _generation) _pending = true;
      return inFlight;
    }
    _runningGeneration = _generation;
    final result = _refreshing = _runRefresh(_generation).whenComplete(() {
      _refreshing = null;
      if (_disposed) return;
      if (_pending) {
        _pending = false;
        unawaited(refreshIfNeeded());
      }
      notifyListeners();
    });
    notifyListeners();
    return result;
  }

  int? _runningGeneration;

  Future<void> _runRefresh(int generation) async {
    bool current() => !_disposed && generation == _generation;
    try {
      final result = await _discover!(current);
      if (!current() || result == null) return;
      final previous = _catalog;
      _catalog = (
        installed: result.installed,
        pages: {
          if (previous != null)
            for (final page in previous.pages.values)
              if (result.failures.containsKey(page.id.plugin)) page.id: page,
          ...result.pages,
        },
        failures: result.failures,
      );
      _valid = true;
      discoveryFailure = null;
    } catch (error) {
      if (!current()) return;
      _valid = false;
      discoveryFailure = error;
    }
  }

  PluginPage currentPage(PluginPage page) => _catalog?.pages[page.id] ?? page;

  bool isMissing(PluginPageId id) {
    final catalog = _catalog;
    return catalog != null &&
        (!catalog.installed.contains(id.plugin) ||
            (!catalog.failures.containsKey(id.plugin) &&
                !catalog.pages.containsKey(id)));
  }

  PluginPageAvailability availability(PluginPageId id) {
    if (!online) return PluginPageAvailability.offline;
    if (discoveryFailure != null || failures.containsKey(id.plugin)) {
      return PluginPageAvailability.failed;
    }
    if (!_valid) return PluginPageAvailability.checking;
    return isMissing(id)
        ? PluginPageAvailability.missing
        : PluginPageAvailability.available;
  }

  Future<void> toggleFavorite(PluginPage page) {
    final exists = favorites.any((entry) => entry.page.id == page.id);
    return _saveFavorites([
      for (final favorite in favorites)
        if (favorite.page.id != page.id) favorite,
      if (!exists) (page: page, pinned: false),
    ]);
  }

  Future<void> togglePinned(PluginPageId id) async {
    final target = favorites.where((entry) => entry.page.id == id).firstOrNull;
    if (target == null) return;
    final next = favorites.where((entry) => entry.page.id != id).toList();
    final boundary = next.where((entry) => entry.pinned).length;
    next.insert(boundary, (page: target.page, pinned: !target.pinned));
    await _saveFavorites(next);
  }

  bool canMoveFavorite(PluginPageId id, int offset) {
    final index = favorites.indexWhere((entry) => entry.page.id == id);
    final next = index + offset;
    return index >= 0 &&
        next >= 0 &&
        next < favorites.length &&
        favorites[index].pinned == favorites[next].pinned;
  }

  Future<void> moveFavorite(PluginPageId id, int offset) async {
    if (!canMoveFavorite(id, offset)) return;
    final index = favorites.indexWhere((entry) => entry.page.id == id);
    final next = favorites.toList();
    final favorite = next.removeAt(index);
    next.insert(index + offset, favorite);
    await _saveFavorites(next);
  }

  Future<void> _saveFavorites(List<PluginFavorite> next) =>
      _save(DashboardHomePreferences(favorites: next, modules: modules));

  Future<void> saveModules(List<OverviewModuleSetting> next) =>
      _save(DashboardHomePreferences(favorites: favorites, modules: next));

  Future<void> _save(DashboardHomePreferences next) async {
    final scope = _scope;
    if (scope == null || !preferencesReady || saving || _disposed) return;
    final identity = _identity;
    final previous = _preferences;
    _preferences = next;
    saving = true;
    storageFailed = false;
    notifyListeners();
    try {
      await _write(scope, next.encode());
    } catch (_) {
      if (_disposed || identity != _identity) return;
      _preferences = previous;
      storageFailed = true;
    }
    if (_disposed || identity != _identity) return;
    saving = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
