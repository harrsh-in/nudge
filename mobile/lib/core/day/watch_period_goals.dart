import 'package:drift/drift.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/habit_log.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/repeat_type.dart';

// How far each "some days per period" item of [items] is in the week, month or year of [date], by item id.
Stream<Map<String, PeriodGoal>> watchPeriodGoals(
  AppDatabase database,
  List<ActionItem> items, {
  required DateTime date,
  required DateTime today,
}) {
  final periodItems = _byPeriod(items);
  if (periodItems.isEmpty) return Stream.value(const {});
  return _query(
    database,
    periodItems,
    date,
  ).watch().map((entries) => _goals(periodItems, entries, date, today));
}

// The same, read once.
Future<Map<String, PeriodGoal>> readPeriodGoals(
  AppDatabase database,
  List<ActionItem> items, {
  required DateTime date,
  required DateTime today,
}) async {
  final periodItems = _byPeriod(items);
  return _goals(
    periodItems,
    await _query(database, periodItems, date).get(),
    date,
    today,
  );
}

List<ActionItem> _byPeriod(List<ActionItem> items) => [
  for (final item in items)
    if (Recurrence.fromRule(item.recurrenceRule).type == RepeatType.times) item,
];

SimpleSelectStatement<$EntriesTable, Entry> _query(
  AppDatabase database,
  List<ActionItem> periodItems,
  DateTime date,
) => database.select(database.entries)
  ..where(
    (entry) =>
        entry.actionId.isIn([for (final item in periodItems) item.actionId]) &
        entry.date.isBiggerOrEqualValue(oldestCountedDate(date)),
  );

Map<String, PeriodGoal> _goals(
  List<ActionItem> periodItems,
  List<Entry> entries,
  DateTime date,
  DateTime today,
) {
  final entriesOf = entriesByItem(entries);
  return {
    for (final item in periodItems)
      item.actionId: HabitLog(
        item,
        entriesOf[item.actionId] ?? const [],
        today,
      ).goalOn(date),
  };
}
