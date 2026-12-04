// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/astrbot_api.dart';

export '../../services/dashboard_session.dart' show DashboardSession;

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

String dashboardSegment(String value) => Uri.encodeComponent(value);
