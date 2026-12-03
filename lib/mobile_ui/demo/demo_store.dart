// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'demo_chat.dart';
import 'demo_data.dart';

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
  }

  final chat = DemoChatStore();
  late DemoSnapshot _sample;
  late DateTime _now;
  late DateTime? _lastUpdated;
  late bool _connected;
  late List<DemoActivity> _activity;
  late List<DemoPlugin> _plugins;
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
    startedAt: _sample.startedAt,
    activity: _activity,
    platforms: _sample.platforms,
    providers: _sample.providers,
    plugins: _plugins,
    sessions: _sample.sessions,
  );

  void selectScenario(DemoScenario scenario) {
    _load(scenario);
    notifyListeners();
  }

  void setPluginEnabled(String name, bool enabled) {
    if (!_connected) return;
    final index = _plugins.indexWhere((plugin) => plugin.name == name);
    if (index < 0 || _plugins[index].enabled == enabled) return;
    final plugins = [..._plugins];
    plugins[index] = (name: name, enabled: enabled);
    _plugins = List.unmodifiable(plugins);
    _lastUpdated = _now;
    notifyListeners();
  }

  // Demo time is advanced by callers. There are no wall-clock timers.
  void advance(Duration duration) {
    if (duration.isNegative) throw ArgumentError.value(duration, 'duration');
    final target = _now.add(duration);
    while (_nextEvent < _timeline.length) {
      final scheduled = _timeline[_nextEvent];
      final at = demoStart.add(scheduled.after);
      if (at.isAfter(target)) break;
      _nextEvent++;
      switch (scheduled.event) {
        case DemoActivityEvent(:final messages, :final tokens):
          _activity = List.unmodifiable([
            ..._activity,
            (at: at, messages: messages, tokens: tokens),
          ]);
          _lastUpdated = at;
        case DemoConnectionEvent(:final connected):
          _connected = connected;
          if (connected) _lastUpdated = at;
      }
      _events.add((at: at, event: scheduled.event));
    }
    _now = target;
    notifyListeners();
  }

  void _load(DemoScenario scenario) {
    _sample = demoSample(scenario);
    chat.reset(_sample.sessions);
    _now = demoStart;
    _lastUpdated = _sample.lastUpdated;
    _connected = _sample.connected;
    _activity = _sample.activity;
    _plugins = _sample.plugins;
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
    chat.dispose();
    super.dispose();
  }
}
