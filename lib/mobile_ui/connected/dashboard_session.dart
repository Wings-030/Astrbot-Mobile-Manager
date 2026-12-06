// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

import '../../core/api/astrbot_api.dart';
import '../../services/dashboard_session.dart';

export '../../services/dashboard_session.dart' show DashboardSession;

class DashboardConnectionScope extends InheritedWidget {
  DashboardConnectionScope({
    super.key,
    required DashboardSession session,
    required super.child,
  }) : lease = session.refreshLease;

  final int? lease;

  static DashboardConnectionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DashboardConnectionScope>();

  @override
  bool updateShouldNotify(DashboardConnectionScope oldWidget) =>
      lease != oldWidget.lease;
}

String? dashboardLabel(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

Map<String, dynamic> dashboardObject(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

List<Map<String, dynamic>> dashboardRecords(Object? value) {
  if (value is List &&
      value.every((record) => record is Map<String, dynamic>)) {
    return value.cast<Map<String, dynamic>>();
  }
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}
