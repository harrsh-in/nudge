import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show DateUtils;
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/habit_score.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/log_span.dart';
import 'package:nudge/core/period.dart';
import 'package:nudge/core/status_style.dart';
import 'package:nudge/core/streak.dart';
import 'package:nudge/features/habit/habit_counts.dart';

import 'habit_fixtures.dart';

const done = ItemStatus.done;

void main() {
  group('streak', () {
    test('counts done days, and an open today does not break it', () {
      final log = habitLog({
        '2026-12-15': done,
        '2026-12-16': done,
        '2026-12-17': done,
        '2026-12-19': done,
        '2026-12-20': done,
        '2026-12-21': done,
      }, start: '2026-12-15');
      expect(streak(log.steps), (current: 3, best: 3));
    });

    test('a fail or a missed day breaks it, a skip does not', () {
      final log = habitLog({
        '2026-12-17': done,
        '2026-12-18': ItemStatus.skipped,
        '2026-12-19': done,
        '2026-12-20': ItemStatus.failed,
        '2026-12-21': done,
      }, start: '2026-12-17');
      expect(streak(log.steps), (current: 1, best: 2));
      final missed = habitLog({'2026-12-20': done}, start: '2026-12-20');
      expect(streak(missed.steps), (current: 0, best: 1));
    });

    test('a mark made late mends the run', () {
      const marks = {'2026-12-19': done, '2026-12-21': done};
      expect(streak(habitLog(marks, start: '2026-12-19').steps), (
        current: 1,
        best: 1,
      ));
      final mended = habitLog({
        ...marks,
        '2026-12-20': done,
      }, start: '2026-12-19');
      expect(streak(mended.steps), (current: 3, best: 3));
    });

    test('a fully skipped week neither adds to the run nor breaks it', () {
      // Done in the weeks of the 1st and the 14th. Every day of the week of the 7th is skipped.
      final log = habitLog({
        '2026-12-01': done,
        for (var day = 7; day <= 13; day++)
          isoDate(DateTime(2026, 12, day)): ItemStatus.skipped,
        '2026-12-14': done,
      }, recurrence: timesPer(1, Period.week));
      expect(streak(log.steps), (current: 2, best: 2));
      expect(habitScore(log.steps), (percent: 100, done: 2, total: 2));
    });

    test('a fully skipped month and year are left out too', () {
      for (final (period, start, days) in [
        (Period.month, DateTime(2026, 11), 30),
        (Period.year, DateTime(2025), 365),
      ]) {
        final log = habitLog(
          {
            for (var day = 0; day < days; day++)
              isoDate(DateUtils.addDaysToDate(start, day)): ItemStatus.skipped,
          },
          start: isoDate(start),
          recurrence: timesPer(3, period),
        );
        expect(log.steps.first.status, ItemStatus.skipped, reason: '$period');
        expect(habitScore(log.steps), isNull, reason: '$period');
      }
    });

    test('the label counts days, or periods for some days per period', () {
      final daily = habitLog({});
      expect(stepLabel(daily, 1), '1 day');
      expect(stepLabel(daily, 3), '3 days');
      final weekly = habitLog({}, recurrence: timesPer(2, Period.week));
      expect(stepLabel(weekly, 2), '2 weeks');
    });

    test('some days per period counts periods', () {
      final log = habitLog(
        {
          '2026-12-14': done,
          '2026-12-15': done,
          '2026-12-21': done,
          '2026-12-22': done,
        },
        recurrence: timesPer(2, Period.week),
        start: '2026-12-14',
      );
      expect(streak(log.steps), (current: 2, best: 2));
    });
  });

  test('the score is done out of done and failed, null with neither', () {
    expect(habitScore(habitLog({}, start: '2026-12-22').steps), isNull);
    // December 18 has no mark, so it is failed. Today is open and does not count.
    final log = habitLog({
      '2026-12-19': done,
      '2026-12-20': ItemStatus.skipped,
      '2026-12-21': done,
    }, start: '2026-12-18');
    expect(habitScore(log.steps), (percent: 67, done: 2, total: 3));
  });

  test('the score is rounded, 100 with no fail and 0 with no done day', () {
    int? percent(List<ItemStatus> statuses) => habitScore([
      for (final status in statuses) (day: testToday, status: status),
    ])?.percent;
    const failed = ItemStatus.failed;
    expect(percent([done, failed, failed]), 33);
    expect(percent([done, done, failed]), 67);
    expect(percent([done, ItemStatus.skipped]), 100);
    expect(percent([failed, ItemStatus.pending]), 0);
    expect(percent([ItemStatus.skipped, ItemStatus.pending]), isNull);
    expect(percent([]), isNull);
  });

  test('a week over New Year belongs to the year and month it starts in', () {
    // Monday, December 28 2026 to Sunday, January 3 2027.
    final log = habitLog(
      {'2027-01-01': done},
      start: '2026-12-28',
      recurrence: timesPer(1, Period.week),
      today: DateTime(2027, 1, 5),
    );
    List<ItemStatus> steps(Period period, DateTime day) => [
      for (final step in LogSpan(log, period, day).steps) step.status,
    ];
    expect(steps(Period.year, DateTime(2026, 12, 31)), [done]);
    expect(steps(Period.month, DateTime(2026, 12, 31)), [done]);
    expect(steps(Period.year, DateTime(2027, 1, 5)), [ItemStatus.pending]);
  });

  test('the score goes from green to amber, orange and red', () {
    const colors = AppColors.light;
    for (final (percent, color) in [
      (100, colors.done),
      (75, colors.done),
      (74, colors.pending),
      (50, colors.pending),
      (49, colors.orange),
      (25, colors.orange),
      (24, colors.failed),
      (0, colors.failed),
    ]) {
      expect(scoreColor(colors, percent), color, reason: '$percent%');
    }
  });

  group('span', () {
    final log = habitLog({
      '2025-12-31': done,
      '2026-11-29': done,
      '2026-11-30': done,
      '2026-12-01': done,
      '2026-12-08': done,
      '2026-12-20': ItemStatus.failed,
      '2026-12-21': done,
      '2026-12-22': done,
    }, start: '2025-12-30');
    final december = LogSpan(log, Period.month, testToday);
    final year = LogSpan(log, Period.year, testToday);

    test('holds only its own days', () {
      expect((december.title, year.title), ('December 2026', '2026'));
      expect((december.days.length, december.steps.length), (22, 22));
      // The run that began in November is cut at the month.
      expect(streak(december.steps).best, 2);
      expect(streak(year.steps).best, 3);
      expect(statusTotals(december), {
        done: 4,
        ItemStatus.failed: 1,
        ItemStatus.pending: 17,
        ItemStatus.skipped: 0,
      });
    });

    test('a past day with no mark is missed, an open today is not', () {
      expect(december.hasMissedDay, isTrue);
      final fresh = LogSpan(
        habitLog({}, start: '2026-12-22'),
        Period.month,
        testToday,
      );
      expect(fresh.hasMissedDay, isFalse);
      expect(statusTotals(fresh).values, everyElement(0));
    });

    test('has no steps when one step is longer than the span', () {
      final yearly = habitLog({}, recurrence: timesPer(9, Period.year));
      expect(LogSpan(yearly, Period.month, testToday).steps, isEmpty);
      expect(LogSpan(yearly, Period.year, testToday).steps.length, 1);
    });
  });
}
