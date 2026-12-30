import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/day/day_item.dart';
import 'package:nudge/core/day/progress_label.dart';
import 'package:nudge/core/day/watch_day_items.dart';
import 'package:nudge/core/habit_log.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/period.dart';
import 'package:nudge/features/today/due_color.dart';

import 'habit_fixtures.dart';

ActionItem _item(
  String title, {
  String? time,
  int priority = 4,
  ActionKind kind = ActionKind.habit,
  String start = '2026-12-01',
}) => habitItem(
  start: start,
  time: time,
  priority: priority,
).copyWith(actionId: title, title: title, kind: kind);

// The titles of Today in the order of the list. [marks] are the results of today, or of its own date for a task.
Future<List<String>> _today(
  List<ActionItem> items, {
  Map<String, ItemStatus> marks = const {},
  Map<String, PeriodGoal> goals = const {},
  Set<String> held = const {},
}) async {
  final database = await habitDatabase();
  addTearDown(database.close);
  await database.delete(database.actions).go();
  for (final item in items) {
    await database.into(database.actions).insert(item);
  }
  final listed = await watchDayItems(
    database,
    date: testToday,
    today: testToday,
  ).first;
  return [
    for (final dayItem in sortDay([
      for (final item in listed)
        DayItem(
          item,
          date: testToday,
          today: testToday,
          entry: switch (marks[item.title]) {
            null => null,
            final status => entry(
              item.kind == ActionKind.oneOff
                  ? item.startDate
                  : isoDate(testToday),
              status,
            ).copyWith(actionId: item.actionId),
          },
          goal: goals[item.title],
        ),
    ], held: held))
      dayItem.item.title,
  ];
}

void main() {
  group('order of Today', () {
    test('a row just ticked stays where it was', () async {
      expect(
        await _today(
          [
            _item('Late', kind: ActionKind.oneOff, start: '2026-12-21'),
            _item('Ticked', time: '06:00'),
            _item('Done before', time: '05:00'),
            _item('Open', time: '07:00'),
          ],
          marks: {
            'Late': ItemStatus.done,
            'Ticked': ItemStatus.done,
            'Done before': ItemStatus.done,
          },
          held: {'Late', 'Ticked'},
        ),
        ['Late', 'Ticked', 'Open', 'Done before'],
      );
    });

    test('by time, no time last, then priority, then title', () async {
      expect(
        await _today([
          _item('no time, P4'),
          _item('no time, P1', priority: 1),
          _item('Late evening', time: '21:00'),
          _item('b at noon', time: '12:00'),
          _item('A at noon', time: '12:00'),
          _item('urgent at noon', time: '12:00', priority: 1),
          _item('Early', time: '06:00'),
        ]),
        [
          'Early',
          'urgent at noon',
          'A at noon',
          'b at noon',
          'Late evening',
          'no time, P1',
          'no time, P4',
        ],
      );
    });

    test('late tasks, oldest first, then open, then finished', () async {
      ActionItem task(String title, String start) =>
          _item(title, kind: ActionKind.oneOff, start: start);
      expect(
        await _today(
          [
            _item('done habit', time: '05:00'),
            _item('failed habit', time: '05:30'),
            _item('skipped habit', time: '05:45'),
            _item('open habit', time: '23:00'),
            _item('met goal', time: '06:00'),
            task('late yesterday', '2026-12-21'),
            task('late last week', '2026-12-15'),
            task('task of today', '2026-12-22'),
          ],
          marks: {
            'done habit': ItemStatus.done,
            'failed habit': ItemStatus.failed,
            'skipped habit': ItemStatus.skipped,
          },
          goals: {'met goal': (done: 2, target: 2, period: Period.week)},
        ),
        [
          'late last week',
          'late yesterday',
          'open habit',
          'task of today',
          'done habit',
          'failed habit',
          'skipped habit',
          'met goal',
        ],
      );
    });
  });

  test('the line above the list counts done items out of those waiting', () {
    String? label(List<ItemStatus> statuses, {bool isToday = true}) =>
        progressLabel(statuses, isToday: isToday);
    const done = ItemStatus.done;
    const pending = ItemStatus.pending;
    const skipped = ItemStatus.skipped;
    expect(label([done, pending, ItemStatus.failed]), '1 of 3 done');
    expect(label([pending, pending]), '0 of 2 done');
    expect(label([done, done, skipped]), allDoneLabel);
    // A past day keeps its count: "All done for today" is for today.
    expect(label([done, done], isToday: false), '2 of 2 done');
    // Nothing to count: an empty day, only skips, or a day ahead.
    expect(label([]), isNull);
    expect(label([skipped, skipped]), isNull);
    expect(label([ItemStatus.upcoming], isToday: false), isNull);
  });

  group('color of the time', () {
    const colors = AppColors.light;
    final noon = testToday.copyWith(hour: 12);

    String colorAt(
      Duration fromTime, {
      ItemStatus status = ItemStatus.pending,
      DateTime? day,
      PeriodGoal? goal,
    }) => switch (dueColor(
      colors,
      day: day ?? testToday,
      time: const TimeOfDay(hour: 12, minute: 0),
      status: status,
      goal: goal,
      now: noon.add(fromTime),
    )) {
      null => 'none',
      final color => color == colors.pending ? 'amber' : 'red',
    };

    test('amber from 30 minutes before to 30 minutes after, then red', () {
      expect(
        [
          for (final minutes in [-31, -30, 0, 30, 31])
            colorAt(Duration(minutes: minutes)),
        ],
        ['none', 'amber', 'amber', 'amber', 'red'],
      );
      expect(colorAt(const Duration(minutes: 30, seconds: 1)), 'red');
      expect(colorAt(-const Duration(minutes: 30, seconds: 1)), 'none');
    });

    test('a time of a past day is red, one of a day ahead has none', () {
      expect(colorAt(Duration.zero, day: DateTime(2026, 12, 21)), 'red');
      expect(colorAt(Duration.zero, day: DateTime(2026, 12, 23)), 'none');
    });

    test('only a pending item has a color', () {
      for (final status in ItemStatus.values) {
        expect(
          colorAt(const Duration(hours: 2), status: status),
          status == ItemStatus.pending ? 'red' : 'none',
          reason: status.name,
        );
      }
    });

    test('for some days per period only today is colored', () {
      const goal = (done: 0, target: 2, period: Period.week);
      expect(colorAt(const Duration(hours: 2), goal: goal), 'red');
      expect(
        colorAt(Duration.zero, day: DateTime(2026, 12, 21), goal: goal),
        'none',
      );
    });
  });

  test('a task of another day is late on this list', () {
    final task = _item('task', kind: ActionKind.oneOff, start: '2026-12-20');
    DayItem on(DateTime date) => DayItem(task, date: date, today: testToday);
    expect(
      (on(testToday).isLate, on(testToday).day),
      (true, DateTime(2026, 12, 20)),
    );
    expect(on(DateTime(2026, 12, 20)).isLate, isFalse);
  });

  test('a met goal is finished and not counted, unless done that day', () {
    DayItem withGoal(ItemStatus? status) => DayItem(
      _item('h'),
      date: testToday,
      today: testToday,
      entry: status == null ? null : entry(isoDate(testToday), status),
      goal: (done: 2, target: 2, period: Period.week),
    );
    expect(
      (withGoal(null).isFinished, withGoal(null).isCounted),
      (true, false),
    );
    expect(withGoal(ItemStatus.done).isCounted, isTrue);
  });
}
