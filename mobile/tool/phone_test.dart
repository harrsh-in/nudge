import 'dart:io';

import 'package:nudge/core/app_name.dart';

import 'test_phone.dart';

// The checks of scripts/phone-test.sh, on the items of tool/phone_seed.dart. Each one says a rule of the memories `notifications`, `product` or `ui`. The reminders come first, as they are due from a minute or two after the start. Arguments: the path of adb, and the release build.

const _alarmScreen = '$applicationId/.AlarmActivity';
const _app = '$applicationId/.MainActivity';

final _failed = <String>[];

Future<void> _check(String name, Future<void> Function() run) async {
  stdout.write('$name ... ');
  try {
    await run();
    stdout.writeln('pass');
  } on Object catch (error) {
    _failed.add(name);
    stdout.writeln('FAIL: $error');
  }
}

void _expect(bool isRight, String problem) {
  if (!isRight) throw StateError(problem);
}

// It came in the first seconds of the minute it names.
void _expectOnTheMinute(Shown shown) => _expect(
  shown.posted.second < 10,
  '${shown.title} came at ${shown.posted}, not on its minute (${shown.text})',
);

Future<void> main(List<String> arguments) async {
  final [adb, release] = arguments;
  final phone = TestPhone(adb);
  final clock = await phone.shell('date +%H%M');
  if (int.parse(clock) > 2320) {
    stderr.writeln('Too close to midnight for the reminders. Run it later.');
    exit(1);
  }
  final zone = await phone.shell('getprop persist.sys.timezone');
  final stayOn = await phone.shell(
    'settings get global stay_on_while_plugged_in',
  );
  await phone.shell('svc power stayon usb');

  try {
    await _reminders(phone);
    await _restart(phone);
    await _appChecks(phone, release, zone);
  } finally {
    await phone.shell('cmd connectivity airplane-mode disable');
    await phone.shell('cmd alarm set-timezone $zone');
    await phone.shell('dumpsys deviceidle unforce');
    await phone.shell('settings put global stay_on_while_plugged_in $stayOn');
    // The test items go, so none of them rings later.
    await phone.shell('pm clear $applicationId');
  }

  stdout.writeln(
    _failed.isEmpty ? '\nAll phone checks passed.' : '\nFailed: $_failed',
  );
  exitCode = _failed.isEmpty ? 0 : 1;
}

Future<void> _reminders(TestPhone phone) async {
  const soon = Duration(minutes: 3);

  await _check(
    'the first open asks for notifications, then usage data',
    () async {
      await phone.start();
      await phone.see('send you notifications');
      _expect(
        await phone.find('Help improve') == null,
        'both questions at once',
      );
      await phone.tap('Allow');
      await phone.tap('No thanks');
      await phone.see('Phone reminder');
    },
  );
  await _coldStart(phone);
  await phone.close();

  await _check('a reminder comes on its minute, with its buttons', () async {
    final reminder = await phone.waitForNotification(
      'Phone reminder',
      limit: soon,
    );
    _expectOnTheMinute(reminder);
    _expect(
      '${reminder.buttons}' == '[Mark done, Snooze]',
      '${reminder.buttons}',
    );
    final count = await phone.waitForNotification('Phone count', limit: soon);
    _expect('${count.buttons}' == '[Snooze]', 'numeric: ${count.buttons}');
  });

  await _check('Mark done saves with the app closed, and logs it', () async {
    await phone.openShade();
    await phone.tap('Mark done');
    await phone.waitForNoNotification('Phone reminder');
    await phone.closeShade();
    await phone.start();
    await phone.see('2 of 9 done');
    await phone.scrollAndTap('Phone reminder');
    await phone.tap('Activity');
    await phone.see('Pending to Done');
    await phone.key('BACK');
    await phone.key('BACK');
    await phone.close();
  });

  await _check('Snooze plans it again in 30 minutes', () async {
    final before = DateTime.now().toUtc();
    await phone.openShade();
    await phone.tap('Snooze');
    await phone.waitForNoNotification('Phone count');
    await phone.closeShade();
    await phone.waitFor(
      'alarm 30 minutes ahead',
      () async =>
          (await phone.alarms()).any((alarm) {
            final wait = alarm.difference(before).inSeconds;
            return wait > 29 * 60 && wait < 31 * 60;
          })
          ? true
          : null,
    );
  });

  // A ringing alarm over an unlocked phone: the tap on it opens the alarm screen.
  for (final (title, how) in [
    ('Phone stop', 'Stop'),
    ('Phone back', 'back'),
    ('Phone snooze', 'Snooze'),
  ]) {
    await _check('the alarm rings, and $how leaves the app closed', () async {
      final alarm = await phone.waitForNotification(title, limit: soon);
      _expectOnTheMinute(alarm);
      _expect('${alarm.buttons}' == '[Snooze, Stop]', '${alarm.buttons}');
      await phone.waitFor(
        'alarm sound',
        () async => await phone.isAlarmSounding() ? true : null,
      );
      await phone.openShade();
      await phone.tap(title);
      await phone.waitFor(
        'alarm screen',
        () async => await phone.front() == _alarmScreen ? true : null,
      );
      // Drawn, as a key pressed before that does not reach the app.
      await phone.see('Stop');
      if (how == 'back') {
        await phone.key('BACK');
      } else {
        await phone.tap(how);
      }
      await phone.waitForNoNotification(title);
      final front = await phone.front();
      _expect(front != _app && front != _alarmScreen, 'in front: $front');
    });
  }

  await _check('an alarm with no answer stops after 10 minutes', () async {
    final alarm = await phone.waitForNotification('Phone silent', limit: soon);
    await phone.waitForNoNotification(
      'Phone silent',
      limit: const Duration(minutes: 11),
    );
    final rang = DateTime.now().difference(alarm.posted);
    stdout.write('(${rang.inSeconds} s) ');
    _expect((rang.inSeconds - 600).abs() < 20, 'it rang for $rang');
  });

  await _check(
    'it wakes a sleeping, locked phone, and Stop leaves it locked',
    () async {
      await phone.start();
      // Only Mark done marked anything: not Stop, back, Snooze or the end of the time of an alarm.
      await phone.see('2 of 9 done');
      await phone.close();
      await phone.key('SLEEP');
      await phone.shell('sleep 5; dumpsys deviceidle force-idle');
      final alarm = await phone.waitForNotification(
        'Phone locked',
        limit: soon,
      );
      _expectOnTheMinute(alarm);
      await phone.waitFor(
        'alarm screen',
        () async => await phone.front() == _alarmScreen ? true : null,
      );
      _expect(await phone.isLocked(), 'the phone is not locked');
      await phone.tap('Stop');
      await phone.waitForNoNotification('Phone locked');
      _expect(await phone.isLocked(), 'Stop unlocked the phone');
      _expect(
        await phone.front() != _app,
        'the app shows over the lock screen',
      );
    },
  );
  await phone.shell('dumpsys deviceidle unforce');
}

Future<void> _restart(TestPhone phone) =>
    _check('reminders are planned again after a restart', () async {
      await phone.adb(['reboot']);
      await phone.adb(['wait-for-device']);
      stdout.write('\n>>> Unlock the phone with your PIN now. ');
      await phone.waitFor('unlocked phone', () async {
        final isReady = await phone.shell('getprop sys.boot_completed') == '1';
        return isReady && !await phone.isLocked() ? true : null;
      }, limit: const Duration(minutes: 10));
      await phone.waitFor(
        'planned alarms',
        () async => (await phone.alarms()).isEmpty ? null : true,
        limit: const Duration(minutes: 2),
      );
    });

// The middle of 5 starts. Each start plans the reminders again, so it runs before the first one is due.
Future<void> _coldStart(TestPhone phone) => _check(
  'a cold start takes under 1 second',
  () async {
    final times = <int>[];
    for (var run = 0; run < 5; run++) {
      await phone.shell('am force-stop $applicationId');
      final report = await phone.shell(
        'am start -W -n $applicationId/.MainActivity',
      );
      // Else it was still there, and the time says nothing.
      _expect(report.contains('LaunchState: COLD'), 'no cold start: $report');
      times.add(int.parse(RegExp(r'TotalTime: (\d+)').firstMatch(report)![1]!));
    }
    times.sort();
    stdout.write('(${times[2]} ms of $times) ');
    _expect(times[2] < 1000, 'the middle of $times ms');
  },
);

// What the app itself does, after the reminders, as closing it by force drops them.
Future<void> _appChecks(TestPhone phone, String release, String zone) async {
  await _check('items and marks stay after a stop and an update', () async {
    await phone.shell('am force-stop $applicationId');
    await phone.adb(['install', '-r', release]);
    await phone.start();
    await phone.see('Phone reminder');
    await phone.see('2 of 9 done');
  });

  await _check('the red line comes and goes with airplane mode', () async {
    await phone.shell('cmd connectivity airplane-mode enable');
    await phone.see('No internet');
    await phone.shell('cmd connectivity airplane-mode disable');
    await phone.waitFor(
      'end of the red line',
      () async => await phone.find('No internet') == null ? true : null,
    );
  });

  await _check(
    'a new time zone plans 10:00 there, with the app closed',
    () async {
      await phone.close();
      for (final next in ['Asia/Tokyo', zone]) {
        await phone.shell('cmd alarm set-timezone $next');
        // "+0900", so 10:00 there is this minute of the day in UTC.
        final offset = int.parse(await phone.shell('date +%z'));
        final minute =
            (600 - (offset ~/ 100) * 60 - offset.remainder(100)) % 1440;
        await phone.waitFor(
          'alarm at 10:00 in $next',
          () async =>
              (await phone.alarms()).any(
                (alarm) => alarm.hour * 60 + alarm.minute == minute,
              )
              ? true
              : null,
          limit: const Duration(minutes: 1),
        );
      }
    },
  );
}
