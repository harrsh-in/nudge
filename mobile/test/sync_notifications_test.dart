import 'dart:isolate';
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/notifications/answer_in_background.dart';
import 'package:nudge/core/notifications/answer_notification.dart';
import 'package:nudge/core/notifications/app_notification.dart';
import 'package:nudge/core/notifications/notification_channel.dart';
import 'package:nudge/core/notifications/overview_time.dart';
import 'package:nudge/core/notifications/snooze_minutes.dart';
import 'package:nudge/core/notifications/sync_notifications.dart';
import 'package:nudge/core/reminder.dart';
import 'package:nudge/core/save_or_tell.dart';
import 'package:nudge/core/write_in_background.dart';

import 'fake_phone.dart';
import 'habit_fixtures.dart';
import 'test_database.dart';

// Far ahead, as the plugin compares with the real clock and refuses a past time.
final _day = DateTime(2099, 12, 22);
final _now = _day.add(const Duration(hours: 8));

void main() {
  late AppDatabase database;

  setUp(() async {
    database = memoryDatabase();
    await database
        .into(database.actions)
        .insert(habitItem(time: '09:00').copyWith(reminder: Reminder.alarm));
    // Off, so only the reminders are planned.
    await ProviderContainer.test()
        .read(overviewTimeProvider.notifier)
        .choose(null);
  });
  tearDown(() => database.close());

  Future<void> sync({DateTime? now}) =>
      withClock(Clock.fixed(now ?? _now), () => syncNotifications(database));

  Future<void> markDone() =>
      saveEntry(database, 'h', _day, status: ItemStatus.done);

  // As the open app does, so a change made outside it is heard. Closed after the test.
  ReceivePort listenLikeApp() {
    final port = ReceivePort();
    addTearDown(port.close);
    IsolateNameServer.registerPortWithName(port.sendPort, databaseChangedPort);
    addTearDown(
      () => IsolateNameServer.removePortNameMapping(databaseChangedPort),
    );
    return port;
  }

  // The "Mark done" button of the notification with [payload], pressed outside the app.
  Future<void> pressMarkDone(String payload) => withClock(
    Clock.fixed(_now),
    () => answerResponse(
      database,
      NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: markDoneAction,
        payload: payload,
      ),
    ),
  );

  test('only what changed goes to the phone', () async {
    await sync();
    expect(fakePhone.planned, hasLength(plannedDays));

    fakePhone.calls.clear();
    await sync();
    expect(fakePhone.argumentsOf('zonedSchedule'), isEmpty);
    expect(fakePhone.argumentsOf('cancel'), isEmpty);

    // Another time replaces each one in place.
    await database
        .update(database.actions)
        .write(const ActionsCompanion(scheduledTime: Value('10:00')));
    await sync();
    expect(fakePhone.planned, hasLength(plannedDays));
    expect(fakePhone.planned.first.time, DateTime(2099, 12, 22, 10));
  });

  test(
    'without exact alarms every reminder is planned a bit loosely',
    () async {
      // Planned before the user turned them off. Android has dropped these, but the plugin still lists them.
      await sync();
      fakePhone
        ..canPlanExact = false
        ..calls.clear();
      await sync();
      expect(fakePhone.argumentsOf('zonedSchedule'), hasLength(plannedDays));
    },
  );

  test('a result removes the planned reminder of that day', () async {
    await sync();
    await markDone();
    await sync();

    expect(fakePhone.planned.first.day, DateTime(2099, 12, 23));
  });

  test('a result removes a shown reminder, but never the overview', () async {
    final reminderId = AppNotification.notificationIdOf('h', _day);
    fakePhone.shown.addAll({
      reminderId: NotificationChannel.alarm.channelId,
      1: NotificationChannel.overview.channelId,
    });
    await sync();
    expect(fakePhone.shown, contains(reminderId));

    await markDone();
    await sync();
    expect(fakePhone.shown.keys, [1]);
  });

  test('a task of yesterday stays on screen, an older one does not', () async {
    for (final (start, shown) in [
      ('2099-12-21', isNotEmpty),
      ('2099-12-20', isEmpty),
    ]) {
      await database
          .update(database.actions)
          .write(
            ActionsCompanion(
              kind: const Value(ActionKind.oneOff),
              startDate: Value(start),
            ),
          );
      fakePhone.shown[AppNotification.notificationIdOf(
            'h',
            DateTime.parse(start),
          )] =
          NotificationChannel.alarm.channelId;
      await sync();
      expect(fakePhone.shown, shown, reason: start);
    }
  });

  test('one that is due at this moment is left alone', () async {
    await ProviderContainer.test()
        .read(overviewTimeProvider.notifier)
        .choose(defaultOverviewTime);
    await sync();
    await sync(now: _day.add(const Duration(hours: 9)));

    expect(
      {
        for (final notification in fakePhone.planned)
          if (notification.day == _day) notification.channel,
      },
      {NotificationChannel.alarm, NotificationChannel.overview},
    );
  });

  test('a snooze stays until the day has a result', () async {
    await sync();
    final [alarm, ...] = fakePhone.planned;
    final ringing = alarm.time;
    await ProviderContainer.test()
        .read(snoozeMinutesProvider.notifier)
        .choose(15);
    await withClock(
      Clock.fixed(ringing),
      () => answerNotification(database, alarm, snoozeAction),
    );
    await sync(now: ringing);

    final snoozed = fakePhone.planned.firstWhere(
      (notification) => notification.isSnoozed,
    );
    expect(snoozed.time, ringing.add(const Duration(minutes: 15)));
    expect((alarm.body, snoozed.body), ('9:00 AM', '9:15 AM'));
    expect(snoozed.day, _day);

    await markDone();
    await sync(now: ringing);
    expect(
      fakePhone.planned.where((notification) => notification.isSnoozed),
      isEmpty,
    );
  });

  for (final minutes in [null, ...snoozeOptions]) {
    test('Snooze waits ${minutes ?? 'the default 10'} minutes', () async {
      if (minutes != null) {
        await ProviderContainer.test()
            .read(snoozeMinutesProvider.notifier)
            .choose(minutes);
      }
      await sync();
      final [alarm, ...] = fakePhone.planned;
      await withClock(
        Clock.fixed(alarm.time),
        () => answerNotification(database, alarm, snoozeAction),
      );
      expect(
        fakePhone.planned
            .firstWhere((notification) => notification.isSnoozed)
            .time,
        alarm.time.add(Duration(minutes: minutes ?? 10)),
      );
    });
  }

  test('a snooze over midnight still marks its own day', () async {
    final late = _day.add(const Duration(hours: 23, minutes: 55));
    await database
        .update(database.actions)
        .write(const ActionsCompanion(scheduledTime: Value('23:55')));
    await sync();
    final [alarm, ...] = fakePhone.planned;
    await withClock(
      Clock.fixed(late),
      () => answerNotification(database, alarm, snoozeAction),
    );
    final snoozed = fakePhone.planned.firstWhere(
      (notification) => notification.isSnoozed,
    );
    expect(snoozed.time, DateTime(2099, 12, 23, 0, 5));

    await withClock(
      Clock.fixed(snoozed.time),
      () => answerNotification(database, snoozed, markDoneAction),
    );
    final entry = await database.select(database.entries).getSingle();
    expect((entry.date, entry.status), ('2099-12-22', ItemStatus.done));
  });

  test('a button of a deleted item does nothing', () async {
    await sync();
    final [alarm, ...] = fakePhone.planned;
    await database
        .update(database.actions)
        .write(const ActionsCompanion(deletedAt: Value(1)));
    fakePhone.calls.clear();

    for (final answer in [markDoneAction, snoozeAction]) {
      await answerNotification(database, alarm, answer);
    }

    expect(await database.select(database.entries).get(), isEmpty);
    expect(fakePhone.argumentsOf('zonedSchedule'), isEmpty);
  });

  test('a delete removes every planned reminder of the item', () async {
    await sync();
    await database
        .update(database.actions)
        .write(const ActionsCompanion(deletedAt: Value(1)));
    await sync();
    expect(fakePhone.planned, isEmpty);
  });

  test('Mark done marks the day of the notification', () async {
    await sync();
    await answerNotification(database, fakePhone.planned.first, markDoneAction);

    final entry = await database.select(database.entries).getSingle();
    expect((entry.date, entry.status), ('2099-12-22', ItemStatus.done));
    final logged = await database.select(database.activities).getSingle();
    expect((logged.date, logged.status), ('2099-12-22', ItemStatus.done));
  });

  test('a button plans the days further', () async {
    await sync();
    final first = fakePhone.planned.first;
    final later = _now.add(const Duration(days: 5));

    await withClock(
      Clock.fixed(later),
      () => writeInBackground(
        database,
        () => answerNotification(database, first, markDoneAction),
      ),
    );

    expect(
      fakePhone.planned.last.day,
      DateTime(2099, 12, 22 + 5 + plannedDays - 1),
    );
  });

  test(
    'an alarm stops by itself after 10 minutes, and Stop marks nothing',
    () async {
      await sync();
      final request = fakePhone.argumentsOf('zonedSchedule').first;
      final details =
          (request! as Map<Object?, Object?>)['platformSpecifics']!
              as Map<Object?, Object?>;
      expect(
        details['timeoutAfter'],
        const Duration(minutes: 10).inMilliseconds,
      );
      fakePhone.calls.clear();

      await answerNotification(database, fakePhone.planned.first, 'stop');

      expect(await database.select(database.entries).get(), isEmpty);
      expect(fakePhone.argumentsOf('zonedSchedule'), isEmpty);
    },
  );

  test('a numeric item has no Mark done, and rings until its target', () async {
    await database.delete(database.actions).go();
    await database
        .into(database.actions)
        .insert(
          habitItem(
            time: '09:00',
            target: 5,
          ).copyWith(reminder: Reminder.alarm),
        );
    await sync();
    final [alarm, ...] = fakePhone.planned;
    expect(alarm.canMarkDone, isFalse);
    expect(alarm.snoozedTo(_now).canMarkDone, isFalse);
    for (final (channel, canMarkDone, buttons) in [
      (NotificationChannel.notification, true, ['Mark done', 'Snooze']),
      (NotificationChannel.notification, false, ['Snooze']),
      (NotificationChannel.alarm, true, ['Snooze', 'Stop']),
    ]) {
      final actions = channel.details(canMarkDone: canMarkDone).actions ?? [];
      expect([for (final action in actions) action.title], buttons);
    }

    for (final (amount, nextDay) in [(3.0, 22), (5.0, 23)]) {
      await saveAmount(database, 'h', _day, amount: amount, target: 5);
      await sync();
      expect(fakePhone.planned.first.day.day, nextDay);
    }
  });

  test('the overview has nothing to answer', () async {
    await answerNotification(
      database,
      AppNotification(
        channel: NotificationChannel.overview,
        day: _day,
        time: _now,
        title: '',
        body: '',
      ),
      markDoneAction,
    );
    expect(await database.select(database.entries).get(), isEmpty);
  });

  test('a button pressed outside the app tells the open app', () async {
    await sync();
    final port = listenLikeApp();

    await pressMarkDone(fakePhone.planned.first.toPayload());

    await port.first;
    expect(fakePhone.planned.first.day, DateTime(2099, 12, 23));
    expect(fakePhone.argumentsOf('show'), isEmpty);
    // The app is not in front, so the mark is sent in the background.
    expect(fakePhone.argumentsOf('registerOneOffTask'), ['sync']);
  });

  test(
    'the open app hears of a saved button also when planning fails',
    () async {
      await sync();
      final port = listenLikeApp();
      await expectLater(
        writeInBackground(
          database,
          () => database.customStatement('DROP TABLE entries'),
        ),
        throwsException,
      );
      await port.first.timeout(const Duration(seconds: 1));
    },
  );

  test('a button that cannot save shows a quiet notification', () async {
    await sync();
    final alarm = fakePhone.planned.first;
    await database.customStatement(
      "CREATE TRIGGER refuse BEFORE INSERT ON entries BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );

    await pressMarkDone(alarm.toPayload());

    final shown =
        fakePhone.argumentsOf('show').single! as Map<Object?, Object?>;
    expect(
      (shown['id'], shown['title'], shown['body'], shown['payload']),
      (alarm.notificationId, saveFailedMessage, alarm.title, alarm.toPayload()),
    );
    expect(
      (shown['platformSpecifics']! as Map<Object?, Object?>)['channelId'],
      NotificationChannel.notification.channelId,
    );
  });
}
