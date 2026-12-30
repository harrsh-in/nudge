import 'package:material_ui/material_ui.dart' show Color, DateUtils;
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/category_colors.dart';
import 'package:nudge/core/category_icons.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/day/day_item.dart';
import 'package:nudge/core/day/goal_label.dart';
import 'package:nudge/core/day/watch_day_entries.dart';
import 'package:nudge/core/day/watch_day_items.dart';
import 'package:nudge/core/day/watch_period_goals.dart';
import 'package:nudge/core/default_categories.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/habit_log.dart';
import 'package:nudge/core/notifications/app_notification.dart';
import 'package:nudge/core/number_format.dart';
import 'package:nudge/core/priorities.dart';
import 'package:nudge/core/pro/apply_item_locks.dart';
import 'package:nudge/core/reminder.dart';
import 'package:nudge/core/streak.dart';

// How many days the widget gets at once. The repeat rules are only in Dart, so a new day shows the right list while the app does not run.
const widgetDays = 7;

// What the widget draws: the list of Today for each of the next [widgetDays] days, with every text made here. The other side is android/.../widget/WidgetData.kt, and a change of the shape needs a new `version`. [appliedSeq] is the last tap the database holds.
Future<Map<String, Object?>> buildWidgetSnapshot(
  AppDatabase database, {
  required int appliedSeq,
  int dayCount = widgetDays,
}) async {
  final now = today();
  await applyItemLocks(database);
  final ending = await proEnding(database);
  final days = <({DateTime date, List<DayItem> items, List<DayItem> open})>[];
  for (var offset = 0; offset < dayCount; offset++) {
    final date = DateUtils.addDaysToDate(now, offset);
    final items = await readDayItems(database, date: date, today: date);
    final entries = await readDayEntries(database, date);
    final goals = await readPeriodGoals(
      database,
      items,
      date: date,
      today: date,
    );
    final dayItems = [
      for (final item in items)
        DayItem(
          item,
          date: date,
          today: date,
          entry: entries[item.actionId],
          goal: goals[item.actionId],
        ),
    ];
    days.add((
      date: date,
      items: sortDay(dayItems),
      // The order with every item open, where the widget puts an unticked one back.
      open: sortDay(dayItems, held: {for (final item in items) item.actionId}),
    ));
  }
  final categories = {
    for (final category in await database.select(database.categories).get())
      category.categoryId: category,
  };
  final streaks = await _streaks(database, {
    for (final day in days)
      for (final DayItem(:item) in day.items)
        if (item.kind == ActionKind.habit) item.actionId: item,
  }, now);
  return {
    'version': 1,
    'appliedSeq': appliedSeq,
    'locksAt': ending?.at.millisecondsSinceEpoch,
    'days': [
      for (final (:date, :items, :open) in days)
        {
          'date': isoDate(date),
          'items': [
            for (final dayItem in items)
              {
                'actionId': dayItem.item.actionId,
                'title': dayItem.item.title,
                // The day a tap marks: a late task keeps its own one.
                'date': isoDate(dayItem.day),
                'status': dayItem.status.name,
                'isOneOff': dayItem.item.kind == ActionKind.oneOff,
                'isNumeric': dayItem.item.target != null,
                'kind': kindLabel(dayItem.item),
                'priority': dayItem.item.priority,
                // As stored, so the widget writes it with the 12 or 24 hours of the phone, like the rows of the app.
                'time': dayItem.item.scheduledTime,
                'reminderIcon': switch (dayItem.item.activeReminder) {
                  (:final reminder, time: _) => reminder.icon.codePoint,
                  null => null,
                },
                // The number of a numeric item.
                'detail': switch (dayItem.item.targetOn(dayItem.entry)) {
                  final target? => dayItem.item.progressLabel(
                    dayItem.entry?.amount ?? 0,
                    target,
                  ),
                  null => '',
                },
                // With every day of the period skipped there is none, as in the app.
                'goal': switch (dayItem.goal) {
                  final goal? when goal.target > 0 => goalLabel(
                    goal,
                    dayItem.day,
                    date,
                  ),
                  _ => null,
                },
                'isGoalReached': dayItem.isGoalMet,
                'due': dayItem.isLate ? dueOn(dayItem.day, date) : null,
                'streak': streaks[dayItem.item.actionId],
                ..._tile(
                  categories[dayItem.item.categoryId] ??
                      categories[otherCategoryId]!,
                ),
                'isGoalMet': dayItem.isGoalMetWithoutDay,
                'place': open.indexOf(dayItem),
                'isLocking':
                    ending?.locked.contains(dayItem.item.actionId) ?? false,
                // So a tap that ends the day of an item takes its reminder away at once.
                'notificationId': AppNotification.notificationIdOf(
                  dayItem.item.actionId,
                  dayItem.day,
                ),
              },
          ],
        },
    ],
  };
}

// What the category tile of a row is drawn with: the widget draws the same icon from the font of the app.
Map<String, int> _tile(ItemCategory category) {
  final color = Color(category.color);
  return {
    'icon': categoryIcon(category.icon).codePoint,
    'tileColor': color.toARGB32(),
    'iconColor': onCategoryColor(color).toARGB32(),
  };
}

// "3 of 5 km | 2 of 3 this week", with only what the item has.
// "3 days", by item id, for each of [habits] that has a running streak.
Future<Map<String, String>> _streaks(
  AppDatabase database,
  Map<String, ActionItem> habits,
  DateTime now,
) async {
  final entriesOf = entriesByItem(
    await (database.select(
      database.entries,
    )..where((entry) => entry.actionId.isIn(habits.keys))).get(),
  );
  final labels = <String, String>{};
  for (final MapEntry(key: actionId, value: item) in habits.entries) {
    final log = HabitLog(item, entriesOf[actionId] ?? const [], now);
    final current = streak(log.steps).current;
    if (current > 0) labels[actionId] = stepLabel(log, current);
  }
  return labels;
}
