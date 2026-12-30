import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/active_items.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/pro/entitlement.dart';
import 'package:nudge/core/pro/kept_items.dart';

// Locks what the plan of this moment does not cover, opens the rest, and returns the locked items. It reads the saved plan, so it also works outside the app.
Future<Set<String>> applyItemLocks(AppDatabase database) async {
  final wanted = await readPro() == null
      ? await itemsOverFreeLimit(database)
      : <String>{};
  if (!setEquals(await lockedIds(database), wanted)) {
    await lockItems(database, wanted);
  }
  return wanted;
}

// The item [actionId], only while a user can open it: null for a locked or a deleted one. The locks are worked out first, as the app may not have run since Pro ended.
Future<ActionItem?> unlockedItem(AppDatabase database, String actionId) async {
  await applyItemLocks(database);
  return (activeItems(
    database,
  )..where((action) => action.actionId.equals(actionId))).getSingleOrNull();
}

// When Pro ends and what is locked from then on, for what is made ahead of time. Null for a plan with no known end: lifetime, or one that renews.
Future<({DateTime at, Set<String> locked})?> proEnding(
  AppDatabase database,
) async {
  final pro = await readPro();
  final end = pro != null && !pro.isRenewing ? pro.endsAt : null;
  return end == null
      ? null
      : (at: end, locked: await itemsOverFreeLimit(database));
}

// The items that are locked now.
Future<Set<String>> lockedIds(AppDatabase database) async => {
  for (final lock in await (database.select(
    database.itemLocks,
  )..where((lock) => lock.isLocked)).get())
    lock.actionId,
};

// Locks [actionIds] and nothing else. Starts with a write, so it waits for one from a notification button.
Future<void> lockItems(AppDatabase database, Set<String> actionIds) =>
    database.batch(
      (batch) => batch
        ..deleteWhere(database.itemLocks, (lock) => lock.isLocked)
        ..insertAll(database.itemLocks, [
          for (final actionId in actionIds)
            ItemLocksCompanion.insert(actionId: actionId, isLocked: true),
        ], mode: InsertMode.insertOrReplace),
    );

// The items that take one of the free places: a finished single task takes none (user choice).
Future<List<ActionItem>> itemsTakingAPlace(AppDatabase database) async {
  final items = await liveItems(database).get();
  final done =
      await (database.select(database.entries)..where(
            (entry) =>
                entry.deletedAt.isNull() &
                entry.status.equalsValue(ItemStatus.done) &
                entry.actionId.isIn(_taskIds(items)),
          ))
          .get();
  final finished = finishedTasks(items, done);
  return [
    for (final item in items)
      if (!finished.contains(item.actionId)) item,
  ];
}

// Whether a Free user has no room for one more item.
Future<bool> isAtFreeLimit(AppDatabase database) async =>
    (await itemsTakingAPlace(database)).length >= freeItemLimit;

// Saves the items a user chose to stay open once Pro has ended.
Future<void> keepItems(AppDatabase database, Set<String> actionIds) =>
    database.batch(
      (batch) => batch
        ..deleteWhere(database.itemLocks, (lock) => lock.isLocked.not())
        ..insertAll(database.itemLocks, [
          for (final actionId in actionIds)
            ItemLocksCompanion.insert(actionId: actionId, isLocked: false),
        ], mode: InsertMode.insertOrReplace),
    );

Iterable<String> _taskIds(List<ActionItem> items) => [
  for (final item in items)
    if (item.kind == ActionKind.oneOff) item.actionId,
];

// The items that are locked for a Free user, whatever the plan is now.
Future<Set<String>> itemsOverFreeLimit(AppDatabase database) async {
  final items = await liveItems(database).get();
  if (items.length <= freeItemLimit) return {};
  final now = today();
  // Only what can matter, as this also runs after each change of the data.
  final entries =
      await (database.select(database.entries)..where(
            (entry) =>
                entry.deletedAt.isNull() &
                (entry.date.isBiggerOrEqualValue(firstActiveDate(now)) |
                    (entry.status.equalsValue(ItemStatus.done) &
                        entry.actionId.isIn(_taskIds(items)))),
          ))
          .get();
  final activities = database.activities;
  final lastMark = activities.changedAt.max();
  final marks =
      await (database.selectOnly(activities)
            ..addColumns([activities.actionId, lastMark])
            ..groupBy([activities.actionId]))
          .get();
  final locks = await database.select(database.itemLocks).get();
  return itemsOverLimit(
    items,
    entries: entries,
    lastMarks: {
      for (final row in marks)
        if ((row.read(activities.actionId), row.read(lastMark)) case (
          final actionId?,
          final time?,
        ))
          actionId: time,
    },
    chosen: {
      for (final lock in locks)
        if (!lock.isLocked) lock.actionId,
    },
    locked: {
      for (final lock in locks)
        if (lock.isLocked) lock.actionId,
    },
    today: now,
  );
}
