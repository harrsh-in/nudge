import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show DateUtils, TimeOfDay;
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/period.dart';

import 'fixed_clock.dart';

void main() {
  test('range rolls with the year: 24 years back, 24 ahead', () {
    final year = today().year;
    expect(calendarStart, DateTime(year - 24));
    expect(calendarEnd, DateTime(year + 24, 12, 31));
    expect(dayIndex(calendarStart), 0);
    expect(inRange(today(), calendarStart, calendarEnd), isTrue);
  });

  test('clampToCalendar keeps dates inside the range', () {
    expect(clampToCalendar(DateTime(1999)), calendarStart);
    expect(clampToCalendar(DateTime(3000)), calendarEnd);
    expect(
      clampToCalendar(DateUtils.addDaysToDate(calendarStart, -1)),
      calendarStart,
    );
    expect(
      clampToCalendar(DateUtils.addDaysToDate(calendarEnd, 1)),
      calendarEnd,
    );
    expect(clampToCalendar(today()), today());
  });

  test('inRange includes both ends', () {
    final first = DateTime(2030, 6, 10);
    final last = DateTime(2030, 6, 20);
    expect(inRange(first, first, last), isTrue);
    expect(inRange(last, first, last), isTrue);
    expect(inRange(DateTime(2030, 6, 9), first, last), isFalse);
    expect(inRange(DateTime(2030, 6, 21), first, last), isFalse);
  });

  test('today changes at midnight, not before', () {
    expect(
      at(DateTime(2026, 12, 31, 23, 59, 59, 999), today),
      DateTime(2026, 12, 31),
    );
    expect(at(DateTime(2027), today), DateTime(2027));
  });

  test('each day counts as one, summer time changes too', () {
    // Both hemispheres change their clocks inside one of these two years.
    var day = DateTime(2026);
    for (var index = dayIndex(day); day.year < 2028; index++) {
      expect(dayIndex(day), index, reason: isoDate(day));
      day = DateUtils.addDaysToDate(day, 1);
    }
  });

  test('a date and a time are stored as plain local values', () {
    expect(isoDate(DateTime(2027, 1, 5)), '2027-01-05');
    expect(isoDate(DateTime(2026, 12, 31, 23, 59)), '2026-12-31');
    for (final (time, text) in [
      (const TimeOfDay(hour: 0, minute: 0), '00:00'),
      (const TimeOfDay(hour: 9, minute: 5), '09:05'),
      (const TimeOfDay(hour: 23, minute: 59), '23:59'),
    ]) {
      expect(timeToDb(time), text);
      expect(timeFromDb(text), time);
    }
  });

  test('a time in a notification is 12-hour', () {
    expect(
      [
        for (final hour in [0, 9, 12, 13, 23])
          notificationTime(TimeOfDay(hour: hour, minute: 5)),
      ],
      ['12:05 AM', '9:05 AM', '12:05 PM', '1:05 PM', '11:05 PM'],
    );
  });

  test('a week starts on Monday, a month and a year on their first day', () {
    final monday = DateTime(2026, 12, 28);
    for (var offset = 0; offset < 7; offset++) {
      final day = DateUtils.addDaysToDate(monday, offset);
      expect(Period.week.startOf(day), monday, reason: isoDate(day));
    }
    expect(Period.week.after(monday), DateTime(2027, 1, 4));
    expect(Period.month.startOf(DateTime(2028, 2, 29)), DateTime(2028, 2));
    expect(Period.month.after(DateTime(2028, 2)), DateTime(2028, 3));
    expect(Period.month.after(DateTime(2026, 12)), DateTime(2027));
    expect(Period.year.startOf(DateTime(2026, 12, 31)), DateTime(2026));
    expect(Period.year.after(DateTime(2026)), DateTime(2027));
  });

  test('a date has its words, with the year only where it can be unclear', () {
    final now = DateTime(2026, 12, 22);
    expect(
      [
        dateTitle(now, now),
        dateTitle(DateTime(2026, 12, 24), now),
        dueOn(DateTime(2026, 12, 5), now),
        dueOn(DateTime(2025, 12, 5), now),
        startsOn(DateTime(2027, 1, 5), now),
        abbreviate('Wednesday'),
        dayLabel(DateTime(2026, 12, 22), ItemStatus.done),
        dayLabel(DateTime(2026, 12, 22), null),
      ],
      [
        'Today',
        'Dec 24, 2026',
        'Due Dec 5',
        'Due Dec 5, 2025',
        'Starts on Jan 5, 2027',
        'Wed',
        '22, Done',
        '22',
      ],
    );
  });

  test('the time left counts days, then hours, then minutes', () {
    final end = DateTime(2027, 1, 4, 18);
    String left(DateTime now) => timeLeftLabel(end, now);
    expect(
      [
        left(DateTime(2026, 12, 28)),
        left(DateTime(2026, 12, 28, 23, 59)),
        left(DateTime(2027, 1, 2, 18)),
        left(DateTime(2027, 1, 3, 10)),
        // Exactly a day before.
        left(DateTime(2027, 1, 3, 18)),
        left(DateTime(2027, 1, 3, 18, 1)),
        left(DateTime(2027, 1, 3, 19)),
        left(DateTime(2027, 1, 4, 16, 30)),
        // Exactly an hour before.
        left(DateTime(2027, 1, 4, 17)),
        left(DateTime(2027, 1, 4, 17, 1)),
        left(DateTime(2027, 1, 4, 17, 59)),
        left(DateTime(2027, 1, 4, 17, 59, 30)),
      ],
      [
        'in 7 days',
        'in 7 days',
        'in 2 days',
        'in 1 day',
        'in 1 day',
        'in 23 hours',
        'in 23 hours',
        'in 1 hour',
        'in 60 minutes',
        'in 59 minutes',
        'in 1 minute',
        'in 1 minute',
      ],
    );
  });

  test('days left are calendar days, across a change of the clocks too', () {
    for (final (now, end) in [
      (DateTime(2027, 3, 12, 18), DateTime(2027, 3, 16, 18)),
      (DateTime(2027, 4, 2, 18), DateTime(2027, 4, 6, 18)),
      (DateTime(2027, 10, 29, 18), DateTime(2027, 11, 2, 18)),
    ]) {
      expect(timeLeftLabel(end, now), 'in 4 days', reason: '$end');
    }
  });

  test('the end of Pro has its hour on the last day only', () {
    final end = DateTime(2026, 12, 22, 17);
    expect(proEndLabel(end, DateTime(2026, 12, 22)), 'today, 5:00 PM');
    expect(proEndLabel(end, DateTime(2026, 12, 21)), 'Dec 22, 2026');
  });
}
