// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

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
