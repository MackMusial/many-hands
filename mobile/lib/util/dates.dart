// Port of src/lib/dates.js.
// Due dates are calendar days stored as 'YYYY-MM-DD' strings, so they never
// shift with time zones (a DateTime at midnight UTC is "yesterday" in Michigan).
import 'package:collection/collection.dart';
import 'package:intl/intl.dart';

String _pad(int n) => n.toString().padLeft(2, '0');

String toIsoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_pad(d.month)}-${_pad(d.day)}';

String todayIso([DateTime? now]) => toIsoDate(now ?? DateTime.now());

/// Builds a local DateTime for a 'YYYY-MM-DD' day.
DateTime parseLocal(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

bool isIsoDate(String? value) => value != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);

/// Whole days between two local calendar days. Rounding absorbs daylight-saving
/// days that are 23 or 25 hours long.
int daysBetween(DateTime from, DateTime to) => (to.difference(from).inHours / 24).round();

// A done task or a resolved issue is never overdue.
const _finished = {'done', 'resolved'};

/// ISO strings compare correctly as plain text: '2026-11-03' < '2026-11-18'.
bool isOverdue(String? dueDate, String status, [DateTime? now]) =>
    dueDate != null && dueDate.compareTo(todayIso(now)) < 0 && !_finished.contains(status);

String formatDue(String iso, [DateTime? now]) {
  final date = parseLocal(iso);
  final today = parseLocal(todayIso(now));
  final days = daysBetween(today, date);
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  final pattern = date.year == today.year ? 'EEE, MMM d' : 'EEE, MMM d, y';
  return DateFormat(pattern).format(date);
}

/// Dated items first, soonest first. Undated items keep their order.
int compareDue(String? a, String? b) {
  if (a != null && b != null) return a.compareTo(b);
  if (a != null) return -1;
  if (b != null) return 1;
  return 0;
}

/// Dart's List.sort is NOT stable (JavaScript's is), so equal items could swap.
/// mergeSort from package:collection is stable, which keeps undated items in order.
List<T> sortedByDue<T>(Iterable<T> items, String? Function(T) dueOf) {
  final list = items.toList();
  mergeSort<T>(list, compare: (a, b) => compareDue(dueOf(a), dueOf(b)));
  return list;
}

/// First day of the month before/after [month].
DateTime shiftMonth(DateTime month, int delta) => DateTime(month.year, month.month + delta, 1);

/// Every day shown on a month calendar: whole weeks, Sunday to Saturday.
List<String> monthDays(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  // DateTime.weekday is 1 (Mon) to 7 (Sun); % 7 makes Sunday 0, like JavaScript's getDay().
  final start = DateTime(first.year, first.month, 1 - first.weekday % 7);
  final end = DateTime(last.year, last.month, last.day + (6 - last.weekday % 7));
  final days = <String>[];
  for (var d = start; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    days.add(toIsoDate(d));
  }
  return days;
}
