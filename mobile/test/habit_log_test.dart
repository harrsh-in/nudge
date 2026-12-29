import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/habit_log.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/period.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/repeat_type.dart';

import 'habit_fixtures.dart';

const _done = ItemStatus.done;
const _skipped = ItemStatus.skipped;

// The days of December 2026 with one status.
Map<String, ItemStatus> _december(Iterable<int> days, ItemStatus status) => {
  for (final day in days) isoDate(DateTime(2026, 12, day)): status,
};

void main() {
  test('a day shows its result, else pending up to today, upcoming after', () {
    final log = HabitLog(habitItem(), [
      entry('2026-12-20', _done),
      entry('2026-12-19', ItemStatus.failed),
      entry('2026-12-18', _skipped),
      entry('2026-12-17', _done, deletedAt: 1),
      entry('2026-12-16', ItemStatus.pending),
      entry('2026-12-24', _skipped),
    ], testToday);
    expect(
      {
        for (final day in [20, 19, 18, 17, 16, 15, 22, 23, 24])
          day: log.statusOn(DateTime(2026, 12, day)),
      },
      {
        20: _done,
        19: ItemStatus.failed,
        18: _skipped,
        // Reset, so it has no result again.
        17: ItemStatus.pending,
        16: ItemStatus.pending,
        15: ItemStatus.pending,
        22: ItemStatus.pending,
        23: ItemStatus.upcoming,
        // A day ahead can be skipped.
        24: _skipped,
      },
    );
  });

  test('a day before the start, after the end or off schedule has none', () {
    final log = habitLog({}, start: '2026-12-07', end: '2026-12-10');
    expect(
      [
        for (final day in [6, 7, 10, 11])
          log.statusOn(DateTime(2026, 12, day)) != null,
      ],
      [false, true, true, false],
    );
    expect(
      habitLog(
        {},
        recurrence: const Recurrence(type: RepeatType.weekdays, days: {1}),
      ).statusOn(testToday),
      isNull,
    );
  });

  test('only a day the habit is on, up to today, can be marked', () {
    final log = habitLog({}, start: '2026-12-07');
    expect(
      [
        for (final day in [6, 7, 22, 23]) log.canMark(DateTime(2026, 12, day)),
      ],
      [false, true, true, false],
    );
  });

  test('a mark off the schedule after an edit counts nowhere', () {
    final marks = _december([14, 15, 16], _done);
    for (final (log, days) in [
      (habitLog(marks, start: '2026-12-15'), 2),
      (habitLog(marks, end: '2026-12-15'), 2),
      (
        habitLog(
          marks,
          recurrence: const Recurrence(type: RepeatType.weekdays, days: {2}),
        ),
        1,
      ),
    ]) {
      expect(log.results, hasLength(days));
      expect(log.steps.where((step) => step.status == _done), hasLength(days));
    }
  });

  test('a day step is a mark, an open today, or a failed past day', () {
    final log = habitLog({
      '2026-12-20': _skipped,
      '2026-12-21': _done,
    }, start: '2026-12-19');
    expect(log.steps.map((step) => step.status), [
      ItemStatus.failed,
      _skipped,
      _done,
      ItemStatus.pending,
    ]);
  });

  test('days run from the start to today, or to an earlier end date', () {
    expect(habitLog({}, start: '2026-12-20').days.length, 3);
    expect(habitLog({}, start: '2026-12-20', end: '2026-12-21').days.length, 2);
    expect(habitLog({}, start: '2026-12-23').days, isEmpty);
  });

  test('notes of a month are listed oldest first, without reset ones', () {
    final log = HabitLog(habitItem(), [
      entry('2026-12-20', _done, note: 'later'),
      entry('2026-12-05', ItemStatus.pending, note: 'first'),
      entry('2026-11-30', _done, note: 'last month'),
      entry('2026-12-10', _done, note: 'gone', deletedAt: 1),
      entry('2026-12-11', _done),
    ], testToday);
    expect(
      [for (final dayNote in log.notesIn(DateTime(2026, 12))) dayNote.note],
      ['first', 'later'],
    );
  });

  group('some days per period', () {
    final twoAWeek = timesPer(2, Period.week);

    HabitLog week(Map<String, ItemStatus> marks, {DateTime? today}) => habitLog(
      marks,
      start: '2026-12-14',
      recurrence: twoAWeek,
      today: today,
    );

    test('only today with the goal unmet is pending, past days are plain', () {
      final today = DateTime(2026, 12, 24);
      final open = week(_december([21], _done), today: today);
      final met = week(_december([21, 22], _done), today: today);
      expect(
        (
          open.statusOn(today),
          open.statusOn(DateTime(2026, 12, 23)),
          open.statusOn(DateTime(2026, 12, 25)),
          met.statusOn(today),
        ),
        (ItemStatus.pending, null, ItemStatus.upcoming, null),
      );
    });

    test('a period is done at the goal, open while it runs, else failed', () {
      final log = habitLog({
        '2026-12-08': _done,
        '2026-12-14': _done,
        '2026-12-15': _done,
        '2026-12-21': _done,
      }, recurrence: twoAWeek);
      // The first week starts before the habit, so its day is the start of the habit.
      expect(log.steps, [
        (day: DateTime(2026, 12), status: ItemStatus.failed),
        (day: DateTime(2026, 12, 7), status: ItemStatus.failed),
        (day: DateTime(2026, 12, 14), status: _done),
        (day: DateTime(2026, 12, 21), status: ItemStatus.pending),
      ]);
    });

    test('the goal is never more than the days the item is on', () {
      ItemStatus firstStep(
        Iterable<int> doneDays,
        Recurrence recurrence, {
        required String start,
        String? end,
      }) => habitLog(
        {for (final day in doneDays) isoDate(DateTime(2026, 11, day)): _done},
        start: start,
        end: end,
        recurrence: recurrence,
      ).steps.first.status;
      final fivePerWeek = timesPer(5, Period.week);

      // The 15th is a Sunday, the only day left in its week.
      expect(firstStep([15], fivePerWeek, start: '2026-11-15'), _done);
      expect(
        firstStep([], fivePerWeek, start: '2026-11-15'),
        ItemStatus.failed,
      );
      // Ends on a Tuesday.
      expect(
        firstStep(
          [16, 17],
          fivePerWeek,
          start: '2026-11-16',
          end: '2026-11-17',
        ),
        _done,
      );
      // November has 30 days.
      expect(
        firstStep(
          [for (var day = 1; day <= 30; day++) day],
          timesPer(31, Period.month),
          start: '2026-11-01',
        ),
        _done,
      );
    });

    // Monday the 14th to Sunday the 20th is one week, over when today is the 22nd.
    test('skipped days lower the goal to the days that are left', () {
      // Six days skipped, so one done day is enough.
      final oneLeft = week({
        ..._december([14, 15, 16, 17, 18, 19], _skipped),
        ..._december([20], _done),
      });
      expect(oneLeft.steps.first.status, _done);
      expect(oneLeft.goalOn(DateTime(2026, 12, 14)).target, 1);

      // Five days left for a goal of 2, so the goal stays 2.
      final fiveLeft = week({
        ..._december([14, 15], _skipped),
        ..._december([16], _done),
      });
      expect(fiveLeft.goalOn(DateTime(2026, 12, 14)).target, 2);
      expect(fiveLeft.steps.first.status, ItemStatus.failed);
    });

    test('a lowered goal that is not met fails', () {
      final log = week(_december([14, 15, 16, 17, 18, 19], _skipped));
      expect(log.steps.first.status, ItemStatus.failed);
    });

    test('a period with every day skipped is skipped', () {
      final log = week(_december([14, 15, 16, 17, 18, 19, 20], _skipped));
      expect(log.steps.first.status, _skipped);
      expect(log.goalOn(DateTime(2026, 12, 14)).target, 0);
    });

    test('a running period is met once the lowered goal is', () {
      // This week: 21 done, 22 to 27 skipped.
      final log = week({
        ..._december([21], _done),
        ..._december([22, 23, 24, 25, 26, 27], _skipped),
      });
      expect(log.goalOn(testToday), (done: 1, target: 1, period: Period.week));
      expect(log.isGoalOpen(testToday), isFalse);
      expect(log.steps.last.status, _done);
    });
  });
}
