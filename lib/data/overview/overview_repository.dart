// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

import '../../core/api/dashboard_protocol.dart';

class OverviewData {
  const OverviewData({
    required this.observedAt,
    this.startedAt,
    this.messages,
    this.tokens,
    this.activeSessions,
    this.messageSeries = const [],
    this.tokenSeries = const [],
    this.onlinePlatforms,
    this.availableProviders,
    this.enabledPlugins,
    this.hasServiceFailures,
  });

  final DateTime observedAt;
  final DateTime? startedAt;
  final int? messages;
  final int? tokens;
  final int? activeSessions;
  final List<int> messageSeries;
  final List<int> tokenSeries;
  final int? onlinePlatforms;
  final int? availableProviders;
  final int? enabledPlugins;
  final bool? hasServiceFailures;
}

class OverviewState {
  const OverviewState({
    required this.online,
    required this.now,
    this.data,
    this.refreshing = false,
    this.cached = false,
    this.partial = false,
    this.cacheFailed = false,
    this.problem,
  });

  final bool online;
  final DateTime now;
  final OverviewData? data;
  final bool refreshing;
  final bool cached;
  final bool partial;
  final bool cacheFailed;
  final AstrBotApiProblem? problem;
}

abstract interface class OverviewRepository implements Listenable {
  OverviewState get state;

  Future<void> refresh({bool force = false});
}
