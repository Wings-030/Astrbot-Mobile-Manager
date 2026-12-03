// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'demo_chat.dart';
import 'demo_data.dart';
import 'demo_management.dart';
import 'demo_settings.dart';

sealed class DemoEvent {
  const DemoEvent();
}

final class DemoActivityEvent extends DemoEvent {
  const DemoActivityEvent({required this.messages, required this.tokens});

  final int messages;
  final int tokens;
}

final class DemoConnectionEvent extends DemoEvent {
  const DemoConnectionEvent({required this.connected});

  final bool connected;
}

typedef _ScheduledEvent = ({Duration after, DemoEvent event});

class DemoStore extends ChangeNotifier {
  DemoStore([DemoScenario scenario = DemoScenario.normal]) {
    _load(scenario);
    management.addListener(_onManagementChanged);
    chat.retrievalEnabled = () => management.chatRetrievalEnabled;
    chat.configuredModels = () => management.chatModels;
    chat.configuredProfiles = () =>
        management.items(ManagedKind.profile).map((profile) => profile.name);
    chat.mappedProfile = management.chatProfileFor;
  }

  final chat = DemoChatStore();
  final management = DemoManagementStore();
  late final settings = DemoSettingsStore(
    onConnectionChanged: _settingsConnection,
    onRestarted: () => _startedAt = _now,
    now: () => _now,
    onLogCleanup: management.clearLogHistory,
  );
  late DemoSnapshot _sample;
  late DateTime _now;
  late DateTime _startedAt;
  late DateTime? _lastUpdated;
  late bool _connected;
  late List<DemoActivity> _activity;
  late List<_ScheduledEvent> _timeline;
  int _nextEvent = 0;

  final _events =
      StreamController<({DateTime at, DemoEvent event})>.broadcast();

  DateTime get now => _now;
  Stream<({DateTime at, DemoEvent event})> get events => _events.stream;

  DemoSnapshot get snapshot => DemoSnapshot(
    scenario: _sample.scenario,
    connected: _connected,
    now: _now,
    lastUpdated: _lastUpdated,
    startedAt: _startedAt,
    activity: _activity,
    platforms: management.services(ManagedKind.platform),
    providers: management.services(ManagedKind.provider),
    plugins: management.plugins,
    sessions: _sample.sessions,
  );

  void selectScenario(DemoScenario scenario) {
    _load(scenario);
    management.refresh();
  }

  void setPluginEnabled(String name, bool enabled) =>
      management.setPluginEnabled(name, enabled);

  void _settingsConnection(bool connected) {
    if (_connected == connected) return;
    _connected = connected;
    if (connected) _lastUpdated = _now;
    management.setClock(_now, connected);
    management.recordTimeline(
      connected ? '设置已恢复样例连接' : '设置已断开样例连接',
      _now,
      disconnected: !connected,
    );
    _events.add((at: _now, event: DemoConnectionEvent(connected: connected)));
    management.refresh();
  }

  void _onManagementChanged() {
    final latestLog = management.logs.firstOrNull?.at;
    if (_connected &&
        latestLog != null &&
        (_lastUpdated == null || latestLog.isAfter(_lastUpdated!))) {
      _lastUpdated = latestLog;
    }
    chat.refreshOptions();
    notifyListeners();
  }

  // Demo time is advanced by callers. There are no wall-clock timers.
  void advance(Duration duration) {
    if (duration.isNegative) throw ArgumentError.value(duration, 'duration');
    final target = _now.add(duration);
    var cursor = _now;
    while (_nextEvent < _timeline.length) {
      final scheduled = _timeline[_nextEvent];
      final at = demoStart.add(scheduled.after);
      if (at.isAfter(target)) break;
      management.advanceJobs(cursor, at);
      cursor = at;
      _nextEvent++;
      switch (scheduled.event) {
        case DemoActivityEvent(:final messages, :final tokens):
          _activity = List.unmodifiable([
            ..._activity,
            (at: at, messages: messages, tokens: tokens),
          ]);
          _lastUpdated = at;
          management.recordTimeline('收到 $messages 条样例消息', at, call: true);
        case DemoConnectionEvent(:final connected):
          if (settings.manualConnection) continue;
          _connected = connected;
          settings.syncTimelineConnection(connected);
          management.setClock(at, connected);
          if (connected) _lastUpdated = at;
          management.recordTimeline(
            connected ? '预览连接已恢复' : '预览连接中断',
            at,
            disconnected: !connected,
          );
      }
      _events.add((at: at, event: scheduled.event));
    }
    management.advanceJobs(cursor, target);
    _now = target;
    management.setClock(target, _connected);
    management.refresh();
  }

  void _load(DemoScenario scenario) {
    _sample = demoSample(scenario);
    chat.reset(_sample.sessions);
    _now = demoStart;
    _startedAt = _sample.startedAt;
    _lastUpdated = _sample.lastUpdated;
    _connected = _sample.connected;
    _activity = _sample.activity;
    management.reset(_sample);
    settings.reset(scenario, connected: _connected);
    _nextEvent = 0;
    _timeline = switch (scenario) {
      DemoScenario.empty => const [],
      DemoScenario.degraded => const [_messageBatch],
      DemoScenario.disconnected => const [_reconnect],
      DemoScenario.normal => const [
        _messageBatch,
        (
          after: Duration(minutes: 2),
          event: DemoConnectionEvent(connected: false),
        ),
        _reconnect,
      ],
    };
  }

  static const _ScheduledEvent _messageBatch = (
    after: Duration(minutes: 1),
    event: DemoActivityEvent(messages: 3, tokens: 180),
  );
  static const _ScheduledEvent _reconnect = (
    after: Duration(minutes: 3),
    event: DemoConnectionEvent(connected: true),
  );

  @override
  void dispose() {
    unawaited(_events.close());
    management.removeListener(_onManagementChanged);
    settings.dispose();
    chat.dispose();
    management.dispose();
    super.dispose();
  }
}
