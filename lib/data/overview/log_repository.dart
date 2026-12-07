// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

import '../../core/api/dashboard_protocol.dart';

class DashboardLog {
  const DashboardLog({
    required this.at,
    required this.level,
    required this.message,
    required this.id,
    this.source,
    this.traceId,
  });

  final DateTime at;
  final String level;
  final String message;
  final String? source;
  final int? traceId;
  final int id;
}

enum LogConnection { sample, stopped, offline, connecting, live, interrupted }

class LogState {
  const LogState({
    required this.entries,
    required this.connection,
    required this.now,
    this.historyLoading = false,
    this.historyProblem,
    this.liveProblem,
    this.historyGeneration = 0,
    this.hasOversizedEntries = false,
  });

  /// Oldest entries first.
  final List<DashboardLog> entries;
  final LogConnection connection;
  final DateTime now;
  final bool historyLoading;
  final AstrBotApiProblem? historyProblem;
  final AstrBotApiProblem? liveProblem;
  final int historyGeneration;
  final bool hasOversizedEntries;
}

abstract interface class LogRepository implements Listenable {
  LogState get state;
}
