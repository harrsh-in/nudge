import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show DateUtils;
import 'package:nudge/core/period.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/repeat_type.dart';

Recurrence _weekdays(Set<int> days) =>
    Recurrence(type: RepeatType.weekdays, days: days);

Recurrence _monthDates(Set<int> days) =>
    Recurrence(type: RepeatType.monthDates, days: days);

Recurrence _yearly(Set<int> days) =>
    Recurrence(type: RepeatType.yearly, days: days);

Recurrence _times(int count, Period period) =>
    Recurrence(type: RepeatType.times, count: count, period: period);

// Every day of [year] the rule is on, after it was saved and read back.
List<DateTime> _daysOn(Recurrence rule, int year) {
  final saved = Recurrence.fromRule(rule.toRule());
  return [
    for (
      var day = DateTime(year);
      day.year == year;
      day = DateUtils.addDaysToDate(day, 1)
    )
      if (saved.occursOn(day)) day,
  ];
}

// The dates of each month of [year] the rule is on.
Map<int, List<int>> _datesByMonth(Set<int> dates, int year) => {
  for (var month = 1; month <= 12; month++)
    month: [
      for (final day in _daysOn(_monthDates(dates), year))
        if (day.month == month) day.day,
    ],
};

void main() {
  test('every day and some days per period are on every day of a year', () {
    for (final rule in [
      const Recurrence(),
      _times(1, Period.week),
      _times(3, Period.month),
      _times(5, Period.year),
    ]) {
      // 2028 has a February 29.
      expect(_daysOn(rule, 2028), hasLength(366), reason: '${rule.type}');
    }
  });

  test('each day of the week is on that day only, all seven on every day', () {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      final days = _daysOn(_weekdays({weekday}), 2027);
      expect(days.map((day) => day.weekday).toSet(), {weekday});
      expect(days.length, greaterThanOrEqualTo(52), reason: '$weekday');
    }
    expect(_daysOn(_weekdays({1, 3}), 2027).map((day) => day.weekday).toSet(), {
      1,
      3,
    });
    expect(_daysOn(_weekdays({1, 2, 3, 4, 5, 6, 7}), 2027), hasLength(365));
  });

  test('a month without the chosen date is skipped', () {
    final byDate = {
      for (final date in [1, 28, 29, 30, 31])
        date: _daysOn(_monthDates({date}), 2027).map((day) => day.month),
    };
    expect(byDate[1], [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
    expect(byDate[28], hasLength(12));
    expect(byDate[29], [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
    expect(byDate[30], [1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
    expect(byDate[31], [1, 3, 5, 7, 8, 10, 12]);
    expect(
      _daysOn(_monthDates({29}), 2028).map((day) => day.month),
      contains(2),
    );
  });

  test('the last day is the 28th, 29th, 30th or 31st, as the month ends', () {
    final common = _datesByMonth({lastDay}, 2027);
    expect(common.values.expand((dates) => dates), [
      31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31, //
    ]);
    expect(_datesByMonth({lastDay}, 2028)[2], [29]);
    // A date and the last day that fall together are one day.
    final both = _datesByMonth({30, lastDay}, 2027);
    expect(
      [both[2], both[4], both[5]],
      [
        [28],
        [30],
        [30, 31],
      ],
    );
  });

  test('a date of the year is on once a year, Feb 29 in leap years only', () {
    expect(_daysOn(_yearly({yearlyDate(1, 1)}), 2027), [DateTime(2027)]);
    expect(_daysOn(_yearly({yearlyDate(12, 31)}), 2027), [
      DateTime(2027, 12, 31),
    ]);
    expect(_daysOn(_yearly({615, 101}), 2027), [
      DateTime(2027),
      DateTime(2027, 6, 15),
    ]);
    final leapDay = _yearly({yearlyDate(2, 29)});
    expect(_daysOn(leapDay, 2027), isEmpty);
    expect(_daysOn(leapDay, 2028), [DateTime(2028, 2, 29)]);
  });

  test('an incomplete rule says what is missing, a complete one nothing', () {
    for (final rule in [
      _weekdays({}),
      _monthDates({}),
      _yearly({}),
      _times(0, Period.week),
      _times(8, Period.week),
      _times(32, Period.month),
      _times(0, Period.year),
    ]) {
      expect(rule.error, isNotNull, reason: rule.toRule());
    }
    for (final rule in [
      const Recurrence(),
      _weekdays({1}),
      _monthDates({lastDay}),
      _yearly({229}),
      _times(1, Period.week),
      _times(7, Period.week),
      _times(31, Period.month),
      _times(1, Period.year),
    ]) {
      expect(rule.error, isNull, reason: rule.toRule());
    }
  });

  // The server takes the same shape (api/src/contracts/action.ts).
  test('a saved rule holds only the fields of its type', () {
    expect(
      [
        for (final rule in [
          const Recurrence(),
          _weekdays({3, 1}),
          _times(2, Period.week),
          _monthDates({lastDay, 1}),
          _yearly({615, 101}),
        ])
          rule.toRule(),
      ],
      [
        '{"type":"daily"}',
        '{"type":"weekdays","days":[1,3]}',
        '{"type":"times","count":2,"period":"week"}',
        '{"type":"monthDates","days":[1,-1]}',
        '{"type":"yearly","days":[101,615]}',
      ],
    );
  });

  test('every type is read back as it was saved', () {
    for (final rule in [
      const Recurrence(),
      _weekdays({2, 7}),
      _monthDates({1, lastDay}),
      _yearly({101, 1231}),
      _times(3, Period.month),
    ]) {
      final read = Recurrence.fromRule(rule.toRule());
      expect(read.type, rule.type);
      expect(read.days, rule.days);
      if (rule.type == RepeatType.times) {
        expect((read.count, read.period), (rule.count, rule.period));
      }
    }
    expect(Recurrence.fromRule(null).type, RepeatType.daily);
  });

  test('summary reads each repeat type in words, in calendar order', () {
    expect(
      [
        for (final rule in [
          const Recurrence(),
          _times(1, Period.week),
          _times(3, Period.month),
          _times(2, Period.year),
          _weekdays({4, 1}),
          _monthDates({lastDay, 5}),
          _yearly({615, 101}),
        ])
          rule.summary,
      ],
      [
        'Every day',
        '1 day per week',
        '3 days per month',
        '2 days per year',
        'Mon, Thu',
        '5, Last',
        'Jan 1, Jun 15',
      ],
    );
  });
}
