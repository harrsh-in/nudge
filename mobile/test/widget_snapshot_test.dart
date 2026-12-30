import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/app_icons.dart';
import 'package:nudge/core/category_colors.dart';
import 'package:nudge/core/category_icons.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/notifications/app_notification.dart';
import 'package:nudge/core/period.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/reminder.dart';
import 'package:nudge/core/repeat_type.dart';
import 'package:nudge/core/widget/widget_snapshot.dart';

import 'fake_phone.dart';
import 'fixed_clock.dart';
import 'habit_fixtures.dart';
import 'test_database.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = memoryDatabase();
    addTearDown(database.close);
  });

  Future<void> add(ActionItem item) =>
      database.into(database.actions).insert(item);

  Future<void> mark(String date, ItemStatus status, {String actionId = 'h'}) =>
      at(
        testNow,
        () =>
            saveEntry(database, actionId, DateTime.parse(date), status: status),
      );

  Future<Map<String, Object?>> build() =>
      at(testNow, () => buildWidgetSnapshot(database, appliedSeq: 4));

  // The items of each day, by date.
  Future<Map<String, List<Map<String, Object?>>>> days() async => {
    for (final day
        in ((await build())['days']! as List<Object?>)
            .cast<Map<String, Object?>>())
      day['date']! as String: (day['items']! as List<Object?>)
          .cast<Map<String, Object?>>(),
  };

  Future<Map<String, Object?>> itemOn(String date, String actionId) async =>
      (await days())[date]!.singleWhere((item) => item['actionId'] == actionId);

  test('holds the next seven days, also with nothing on them', () async {
    final snapshot = await build();
    expect(
      (snapshot['version'], snapshot['appliedSeq'], snapshot['locksAt']),
      (1, 4, null),
    );
    expect((await days()).keys, [
      for (var day = 22; day <= 28; day++) '2026-12-$day',
    ]);
    expect((await days()).values, everyElement(isEmpty));
  });

  test('gives each item what its row shows', () async {
    await add(habitItem());
    await mark('2026-12-20', ItemStatus.done);
    await mark('2026-12-21', ItemStatus.done);

    expect(await itemOn('2026-12-22', 'h'), {
      'actionId': 'h',
      'title': 'Read',
      'date': '2026-12-22',
      'status': 'pending',
      'isOneOff': false,
      'isNumeric': false,
      'kind': 'Habit',
      'priority': 4,
      'time': null,
      'reminderIcon': null,
      'detail': '',
      'goal': null,
      'isGoalReached': false,
      'due': null,
      'streak': '2 days',
      'icon': categoryIcon('Medical').codePoint,
      'tileColor': categoryPalette[13].toARGB32(),
      'iconColor': onCategoryColor(categoryPalette[13]).toARGB32(),
      'isGoalMet': false,
      'isLocking': false,
      'place': 0,
      'notificationId': AppNotification.notificationIdOf('h', testToday),
    });
  });

  test('has no streak once it is broken, and none for a task', () async {
    await add(habitItem());
    await add(habitItem().copyWith(actionId: 'r', kind: ActionKind.recurring));
    await mark('2026-12-19', ItemStatus.done);
    await mark('2026-12-19', ItemStatus.done, actionId: 'r');

    expect((await itemOn('2026-12-22', 'h'))['streak'], isNull);
    expect((await itemOn('2026-12-22', 'r'))['streak'], isNull);
  });

  test('lists an item only on its days', () async {
    await add(
      habitItem(
        rule: const Recurrence(
          type: RepeatType.weekdays,
          days: {DateTime.wednesday},
        ).toRule(),
      ),
    );

    expect(
      [
        for (final MapEntry(:key, :value) in (await days()).entries)
          if (value.isNotEmpty) key,
      ],
      ['2026-12-23'],
    );
  });

  test('puts what is done at the end of the day', () async {
    await add(habitItem());
    await add(habitItem().copyWith(actionId: 'x', title: 'Walk'));
    await mark('2026-12-22', ItemStatus.done);

    expect(
      [
        for (final item in (await days())['2026-12-22']!)
          (item['actionId'], item['place']),
      ],
      [('x', 1), ('h', 0)],
    );
  });

  test('says whether the goal is met without the day itself', () async {
    for (final (actionId, count) in [('h', 2), ('x', 1)]) {
      await add(
        habitItem(rule: timesPer(count, Period.week).toRule())
            .copyWith(actionId: actionId),
      );
      await mark('2026-12-21', ItemStatus.done, actionId: actionId);
      await mark('2026-12-22', ItemStatus.done, actionId: actionId);
    }

    for (final (actionId, isMetWithoutDay) in [('h', false), ('x', true)]) {
      final item = await itemOn('2026-12-22', actionId);
      expect(
        (item['isGoalMet'], item['isGoalReached']),
        (isMetWithoutDay, true),
      );
    }
  });

  test('shows the number and the goal of the period', () async {
    await add(habitItem(target: 5, rule: timesPer(3, Period.week).toRule()));

    Future<(Object?, Object?)> shown(String date) async {
      final item = await itemOn(date, 'h');
      return (item['detail'], item['goal']);
    }

    expect(await shown('2026-12-22'), ('0 of 5 km', '0 of 3 this week'));
    // A day of the next week, made today, is about its own week.
    expect(await shown('2026-12-28'), ('0 of 5 km', '0 of 3 this week'));
  });

  test('keeps a late task on its own day, with its due date', () async {
    await add(habitItem(start: '2026-12-20').copyWith(kind: ActionKind.oneOff));

    for (final date in ['2026-12-22', '2026-12-28']) {
      final item = await itemOn(date, 'h');
      expect(
        (item['date'], item['due'], item['isOneOff'], item['status']),
        ('2026-12-20', 'Due Dec 20', true, 'pending'),
      );
    }
  });

  test('gives the time, the priority and the icon of its reminder', () async {
    for (final (actionId, reminder) in [
      ('h', Reminder.none),
      ('n', Reminder.notification),
      ('a', Reminder.alarm),
    ]) {
      await add(
        habitItem(
          time: '09:05',
          priority: 2,
        ).copyWith(actionId: actionId, reminder: reminder),
      );
    }

    for (final (actionId, icon) in [
      ('h', null),
      ('n', reminderIcon.codePoint),
      ('a', alarmIcon.codePoint),
    ]) {
      final item = await itemOn('2026-12-22', actionId);
      expect(
        (item['kind'], item['time'], item['priority'], item['reminderIcon']),
        ('Habit | P2', '09:05', 2, icon),
      );
    }
  });

  test('draws an item of a lost category as Other', () async {
    await add(habitItem());
    await database.customStatement('PRAGMA foreign_keys = OFF');
    await (database.delete(
      database.categories,
    )..where((category) => category.categoryId.equals('health'))).go();

    final item = await itemOn('2026-12-22', 'h');
    expect(item['icon'], categoryIcon('Shapes').codePoint);
  });

  test('shows a skipped and a failed day, and pending after a reset', () async {
    await add(habitItem());
    for (final status in [ItemStatus.skipped, ItemStatus.failed]) {
      await mark('2026-12-22', status);
      expect((await itemOn('2026-12-22', 'h'))['status'], status.name);
    }

    await at(testNow, () => resetEntry(database, 'h', testToday));
    expect((await itemOn('2026-12-22', 'h'))['status'], 'pending');
  });

  group('over the free limit', () {
    setUp(() async {
      for (final actionId in ['a', 'b', 'c', 'd', 'e', 'f']) {
        await add(habitItem().copyWith(actionId: actionId));
      }
    });

    test('leaves out what is locked for a Free user', () async {
      fakePhone.plan = null;
      expect((await days())['2026-12-22'], hasLength(5));
    });

    test('says what will lock when a known end of Pro comes', () async {
      final end = testNow.add(const Duration(days: 2));
      fakePhone.plan = monthlyPro(end, status: 'canceled');

      expect((await build())['locksAt'], end.millisecondsSinceEpoch);
      final items = (await days())['2026-12-22']!;
      expect(items, hasLength(6));
      expect(items.where((item) => item['isLocking']! as bool), hasLength(1));
    });
  });
}
