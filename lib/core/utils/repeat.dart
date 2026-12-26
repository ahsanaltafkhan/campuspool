/// Dates of a repeating ride: every day in [weekdays] (1 = Monday … 7 =
/// Sunday) from [first] for [weeks] weeks, all at [first]'s time of day.
List<DateTime> repeatDates(DateTime first, Set<int> weekdays, int weeks, {int max = 20}) {
  final out = <DateTime>[];
  for (var i = 0; i < weeks * 7 && out.length < max; i++) {
    // Calendar arithmetic, so the time of day never drifts.
    final d = DateTime(first.year, first.month, first.day + i, first.hour, first.minute);
    if (weekdays.contains(d.weekday)) out.add(d);
  }
  return out;
}

/// Parses the DD/MM/YYYY expiry stored for older licences. The licence is
/// valid through that whole day, so this returns the following midnight.
DateTime? parseExpiry(String? v) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(v?.trim() ?? '');
  if (m == null) return null;
  final day = int.parse(m[1]!), month = int.parse(m[2]!), year = int.parse(m[3]!);
  final d = DateTime(year, month, day);
  if (d.month != month || d.day != day) return null; // e.g. 31/02
  return DateTime(year, month, day + 1);
}
