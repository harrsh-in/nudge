import 'dart:convert';

import 'package:nudge/core/database.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/pro/apply_item_locks.dart';

// A tap on the widget that set the status of one item on one day. The other side is android/.../widget/WidgetStore.kt, and `seq` counts up, so each tap is saved once.
typedef WidgetEvent = ({
  int seq,
  String actionId,
  ItemStatus status,
  int timestamp,
  DateTime day,
});

// The taps of [json], as the widget keeps them: none before the first one.
List<WidgetEvent> parseWidgetEvents(String? json) => [
  for (final event in (jsonDecode(
    json ?? '[]',
  ) as List<Object?>).cast<Map<String, Object?>>())
    (
      seq: event['seq']! as int,
      actionId: event['actionId']! as String,
      status: ItemStatus.values.byName(event['status']! as String),
      timestamp: event['timestamp']! as int,
      day: DateTime.parse(event['dateKey']! as String),
    ),
];

// Saves [events] in order, each with the time of its tap, so a later change of the same day stays. One of a locked or a deleted item is dropped.
Future<void> applyWidgetEvents(
  AppDatabase database,
  List<WidgetEvent> events,
) async {
  for (final (seq: _, :actionId, :status, :timestamp, :day) in events) {
    if (await unlockedItem(database, actionId) == null) continue;
    await saveEntry(database, actionId, day, status: status, at: timestamp);
  }
}
