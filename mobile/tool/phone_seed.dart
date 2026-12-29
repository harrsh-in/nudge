import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/notifications/snooze_minutes.dart';
import 'package:nudge/core/pro/entitlement.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/reminder.dart';
import 'package:nudge/features/create/save_action.dart';

import 'item_named.dart';
import 'lifetime_pro.dart';
import 'run_seed.dart';

// The items of scripts/phone-test.sh, with reminders a few minutes from now. tool/phone_test.dart knows them by their titles, and expects them in this order. The phone test refuses to start near midnight.
Future<void> main() => runSeed((database) async {
  // With Pro, or only 5 of the items would be open.
  await saveEntitlement(Entitlement.fromJson(lifetimePro));
  // The longest one, so a snoozed reminder does not ring again during the test.
  await ProviderContainer().read(snoozeMinutesProvider.notifier).choose(30);
  final now = clock.now();
  var added = 0;

  Future<void> add(
    String title, {
    Reminder reminder = Reminder.none,
    TimeOfDay? time,
    double? target,
  }) async {
    await saveAction(
      database,
      title: title,
      kind: ActionKind.habit,
      start: today(),
      priority: defaultPriority,
      categoryId: 'study',
      recurrence: const Recurrence(),
      target: target,
      unit: target == null ? null : 'km',
      reminder: time == null ? null : (time: time, reminder: reminder),
    );
    added++;
  }

  TimeOfDay inMinutes(int minutes) =>
      TimeOfDay.fromDateTime(now.add(Duration(minutes: minutes)));

  await add('Phone kept');
  await saveEntry(
    database,
    (await itemNamed(database, 'Phone kept')).actionId,
    today(),
    status: ItemStatus.done,
  );
  for (final (title, target) in [
    ('Phone reminder', null),
    ('Phone count', 5.0),
  ]) {
    await add(
      title,
      reminder: Reminder.notification,
      time: inMinutes(2),
      target: target,
    );
  }
  // The silent one rings for 10 minutes, so the locked one comes after it.
  for (final (title, minutes) in [
    ('Phone stop', 4),
    ('Phone back', 5),
    ('Phone snooze', 6),
    ('Phone silent', 7),
    ('Phone locked', 18),
  ]) {
    await add(title, reminder: Reminder.alarm, time: inMinutes(minutes));
  }
  // For the new time zone: it must ring at 10:00 there.
  await add(
    'Phone travel',
    reminder: Reminder.notification,
    time: const TimeOfDay(hour: 10, minute: 0),
  );
  return added;
});
