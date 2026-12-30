import 'package:drift/drift.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';

// The entries of [date], by item id. Of a single task it is the entry of its own date, as a late one shows on today.
Stream<Map<String, Entry>> watchDayEntries(
  AppDatabase database,
  DateTime date,
) => _query(database, date).watch().map(_byItem);

// The same, read once.
Future<Map<String, Entry>> readDayEntries(
  AppDatabase database,
  DateTime date,
) async => _byItem(await _query(database, date).get());

Map<String, Entry> _byItem(List<Entry> rows) => {
  for (final entry in rows) entry.actionId: entry,
};

Selectable<Entry> _query(AppDatabase database, DateTime date) {
  final (entries, actions) = (database.entries, database.actions);
  final isOneOff = actions.kind.equalsValue(ActionKind.oneOff);
  final query =
      database.select(entries).join([
        innerJoin(
          actions,
          actions.actionId.equalsExp(entries.actionId),
          useColumns: false,
        ),
      ])..where(
        (isOneOff & entries.date.equalsExp(actions.startDate)) |
            (isOneOff.not() & entries.date.equals(isoDate(date))),
      );
  return query.map((row) => row.readTable(entries));
}
