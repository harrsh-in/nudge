import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/app_name.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/reminder.dart';
import 'package:nudge/core/sync_phone.dart';
import 'package:nudge/core/widget/sync_widget.dart';
import 'package:nudge/core/widget/widget_events.dart';

import 'fake_phone.dart';
import 'fixed_clock.dart';
import 'habit_fixtures.dart';

// As WidgetData.kt writes them.
String _taps(List<(int, String, {String actionId})> taps) => jsonEncode([
  for (final (seq, status, :actionId) in taps)
    {
      'seq': seq,
      'actionId': actionId,
      'status': status,
      'timestamp': testNow.millisecondsSinceEpoch + seq,
      'dateKey': '2026-12-22',
    },
]);

void main() {
  late AppDatabase database;

  useHabitDatabase((habits) => database = habits);

  Future<void> apply(String json) =>
      at(testNow, () => applyWidgetEvents(database, parseWidgetEvents(json)));

  Future<Entry?> today() => entryOf(database, 'h', testToday).getSingleOrNull();

  Future<List<Activity>> log() => database.select(database.activities).get();

  test('no taps before the first one', () {
    expect(parseWidgetEvents(null), isEmpty);
    expect(parseWidgetEvents('[]'), isEmpty);
  });

  test('saves a tap with the time it was made', () async {
    await apply(_taps([(1, 'done', actionId: 'h')]));

    final time = testNow.millisecondsSinceEpoch + 1;
    final entry = await today();
    expect((entry?.status, entry?.updatedAt), (ItemStatus.done, time));
    expect((await log()).single.changedAt, time);
  });

  test('saves taps in order, the last one stays', () async {
    await apply(
      _taps([(1, 'done', actionId: 'h'), (2, 'pending', actionId: 'h')]),
    );

    expect((await today())?.status, ItemStatus.pending);
    expect(await log(), hasLength(2));
  });

  test('a tap saved twice changes nothing', () async {
    final taps = _taps([(1, 'skipped', actionId: 'h')]);
    await apply(taps);
    await apply(taps);

    expect((await today())?.status, ItemStatus.skipped);
    expect(await log(), hasLength(1));
  });

  test('a later change in the app wins over an older tap', () async {
    await at(
      testNow.add(const Duration(minutes: 1)),
      () => saveEntry(database, 'h', testToday, status: ItemStatus.failed),
    );
    await apply(_taps([(1, 'done', actionId: 'h')]));

    expect((await today())?.status, ItemStatus.failed);
    expect(await log(), hasLength(1));
  });

  test('drops a tap on a deleted or unknown item', () async {
    await (database.update(database.actions))
        .write(const ActionsCompanion(deletedAt: Value(1)));
    await apply(
      _taps([(1, 'done', actionId: 'h'), (2, 'done', actionId: 'gone')]),
    );

    expect(await database.select(database.entries).get(), isEmpty);
  });

  test('drops a tap on a locked item', () async {
    fakePhone.plan = null;
    for (final actionId in ['a', 'b', 'c', 'd', 'e']) {
      await database
          .into(database.actions)
          .insert(habitItem(priority: 1).copyWith(actionId: actionId));
    }
    await apply(_taps([(1, 'done', actionId: 'h')]));

    expect(await today(), isNull);
  });

  group('the sync with the widget', () {
    Map<String, Object?> snapshot() =>
        jsonDecode(fakePhone.widgetData[widgetSnapshotKey]! as String)
            as Map<String, Object?>;

    Future<void> sync() => at(testNow, () => syncWidget(database));

    test('saves what is new and remembers how far it came', () async {
      fakePhone.widgetData[widgetEventsKey] = _taps([
        (1, 'failed', actionId: 'h'),
        (2, 'done', actionId: 'h'),
      ]);
      await sync();

      expect((await today())?.status, ItemStatus.done);
      expect(snapshot()['appliedSeq'], 2);
    });

    test('writes nothing for taps it has saved', () async {
      fakePhone.widgetData[widgetEventsKey] = _taps([
        (1, 'done', actionId: 'h'),
      ]);
      await sync();
      var changes = 0;
      final listening = database.dataChanges.listen((_) => changes++);
      addTearDown(listening.cancel);
      await sync();
      await pumpEventQueue();

      // Else each sync would start the next one.
      expect(changes, 0);
      expect(snapshot()['appliedSeq'], 1);
    });

    test('keeps no item while there is no widget, and still saves', () async {
      fakePhone.hasWidget = false;
      fakePhone.widgetData[widgetEventsKey] = _taps([
        (1, 'done', actionId: 'h'),
      ]);
      await sync();

      expect((await today())?.status, ItemStatus.done);
      expect(snapshot()['days'], isEmpty);
      expect(snapshot()['appliedSeq'], 1);
      expect(fakePhone.argumentsOf('updateWidget'), isEmpty);
      expect(fakePhone.argumentsOf('scheduleWidgetUpdates'), isEmpty);
    });

    test('empties and fills the copy as widgets come and go', () async {
      fakePhone.widgetData[widgetEventsKey] = _taps([
        (1, 'done', actionId: 'h'),
      ]);
      for (final (hasWidget, days) in [(true, 7), (false, 0), (true, 7)]) {
        fakePhone.hasWidget = hasWidget;
        await sync();
        expect(snapshot()['days'], hasLength(days));
      }

      expect(await log(), hasLength(1));
    });

    test('has the widget drawn now, at each midnight and at a lock', () async {
      final end = testNow.add(const Duration(hours: 1));
      fakePhone.plan = monthlyPro(end, status: 'canceled');
      await sync();

      const provider = '$applicationId.widget.NudgeWidgetProvider';
      final [redraw as Map<Object?, Object?>] = fakePhone.argumentsOf(
        'updateWidget',
      );
      expect(redraw['qualifiedAndroidName'], provider);
      final [schedule as Map<Object?, Object?>] = fakePhone.argumentsOf(
        'scheduleWidgetUpdates',
      );
      expect(schedule['qualifiedAndroidName'], provider);
      expect(schedule['updateTimes'], [
        for (var day = 23; day <= 29; day++)
          DateTime(2026, 12, day).millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
      ]);
    });

    test('a broken widget does not stop the reminders', () async {
      // Far ahead, as the plugin refuses a past time.
      final morning = DateTime(2099, 12, 22, 8);
      await database
          .update(database.actions)
          .write(
            const ActionsCompanion(
              scheduledTime: Value('09:00'),
              reminder: Value(Reminder.alarm),
            ),
          );
      fakePhone.widgetData[widgetSnapshotKey] = 'broken';
      await withClock(Clock.fixed(morning), () => syncPhone(database));

      expect(fakePhone.planned, isNotEmpty);
    });
  });
}
