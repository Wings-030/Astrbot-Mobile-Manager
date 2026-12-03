// SPDX-License-Identifier: AGPL-3.0-or-later
import 'demo_data.dart';

class DemoSchedule {
  DemoSchedule._(this._values, this._everyDay, this._everyWeekday);

  final List<List<int>> _values;
  final bool _everyDay;
  final bool _everyWeekday;

  static DemoSchedule? parse(String expression) {
    final fields = expression.trim().split(RegExp(r'\s+'));
    const bounds = [(0, 59), (0, 23), (1, 31), (1, 12), (0, 7)];
    if (fields.length != bounds.length) return null;
    final values = <List<int>>[];
    for (final (index, field) in fields.indexed) {
      final (minimum, maximum) = bounds[index];
      final options = <int>{};
      for (final expression in field.split(',')) {
        final parts = expression.split('/');
        final step = parts.length == 1 ? 1 : int.tryParse(parts.last);
        if (parts.length > 2 || step == null || step <= 0) return null;
        final range = parts.first.split('-');
        final all = parts.first == '*';
        final start = all ? minimum : int.tryParse(range.first);
        final end = all || range.length == 1 && parts.length == 2
            ? maximum
            : int.tryParse(range.last);
        if (range.length > 2 ||
            start == null ||
            end == null ||
            start < minimum ||
            end > maximum ||
            start > end) {
          return null;
        }
        for (var value = start; value <= end; value += step) {
          options.add(index == 4 ? value % 7 : value);
          if (step > end - value) break;
        }
      }
      values.add(options.toList()..sort());
    }
    return DemoSchedule._(values, fields[2] == '*', fields[4] == '*');
  }

  DateTime? next(DateTime after) {
    final serverTime = after.add(demoTimeZone);
    var date = DateTime.utc(serverTime.year, serverTime.month, serverTime.day);
    final until = DateTime.utc(date.year + 5, date.month, date.day);
    while (date.isBefore(until)) {
      final day = _values[2].contains(date.day);
      final weekday = _values[4].contains(date.weekday % 7);
      final matchesDate = switch ((_everyDay, _everyWeekday)) {
        (true, _) => weekday,
        (_, true) => day,
        _ => day || weekday,
      };
      if (_values[3].contains(date.month) && matchesDate) {
        for (final hour in _values[1]) {
          for (final minute in _values[0]) {
            final at = date.add(
              Duration(hours: hour, minutes: minute) - demoTimeZone,
            );
            if (at.isAfter(after)) return at;
          }
        }
      }
      date = date.add(const Duration(days: 1));
    }
    return null;
  }
}
