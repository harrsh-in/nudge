import 'dart:io';

import 'package:nudge/core/app_name.dart';

// What the phone test reads from and does on the connected phone, all over adb. Set ANDROID_SERIAL with more than one phone.

/// A part of the screen with its text, and the middle of it.
typedef Part = ({String label, int x, int y});

/// A notification of the app that is on screen.
typedef Shown = ({
  String title,
  String text,
  List<String> buttons,
  DateTime posted,
});

class TestPhone {
  TestPhone(this._adb);

  final String _adb;

  Future<String> adb(List<String> arguments) async {
    final result = await Process.run(_adb, arguments);
    if (result.exitCode != 0) {
      throw StateError('adb ${arguments.join(' ')}: ${result.stderr}');
    }
    return result.stdout as String;
  }

  Future<String> shell(String command) async =>
      (await adb(['shell', command])).trim();

  // Every part of the screen that has a text, read by Android's own UI Automator.
  Future<List<Part>> screen() async {
    const file = '/sdcard/nudge_phone_test.xml';
    final xml = await shell(
      'rm -f $file; uiautomator dump $file >/dev/null 2>&1; cat $file 2>/dev/null',
    );
    final parts = <Part>[];
    for (final match in RegExp('<node [^>]*>').allMatches(xml)) {
      final node = match[0]!;
      String read(String name) =>
          RegExp(' $name="([^"]*)"').firstMatch(node)?[1] ?? '';
      final label = [read('text'), read('content-desc')]
          .where((text) => text.isNotEmpty)
          .join('\n')
          .replaceAll('&#10;', '\n')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'")
          .replaceAll('&amp;', '&');
      final bounds = RegExp(r'\d+').allMatches(read('bounds')).toList();
      if (label.isEmpty || bounds.length != 4) continue;
      final [left, top, right, bottom] = [
        for (final edge in bounds) int.parse(edge[0]!),
      ];
      parts.add((label: label, x: (left + right) ~/ 2, y: (top + bottom) ~/ 2));
    }
    return parts;
  }

  // Waits until [read] gives something, and fails with [what] after [limit].
  Future<T> waitFor<T>(
    String what,
    Future<T?> Function() read, {
    Duration limit = const Duration(seconds: 30),
  }) async {
    final end = DateTime.now().add(limit);
    while (true) {
      if (await read() case final found?) return found;
      if (DateTime.now().isAfter(end)) throw StateError('no $what');
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  // The part that says just [text], such as a button, before one that only has it, such as a question with the word in it.
  Future<Part?> find(String text) async {
    final parts = await screen();
    return parts.where((part) => part.label == text).firstOrNull ??
        parts.where((part) => part.label.contains(text)).firstOrNull;
  }

  Future<Part> see(String text, {Duration? limit}) => waitFor(
    '"$text" on screen',
    () => find(text),
    limit: limit ?? const Duration(seconds: 30),
  );

  Future<void> tapAt(Part part) => shell('input tap ${part.x} ${part.y}');

  Future<void> tap(String text) async => tapAt(await see(text));

  // Scrolls down until [text] shows, then taps it.
  Future<void> scrollAndTap(String text) async {
    var swipes = 0;
    final part = await waitFor('"$text" on screen', () async {
      final found = await find(text);
      if (found == null && swipes++ < 8) {
        await shell('input swipe 600 1800 600 900 300');
      }
      return found;
    });
    await tapAt(part);
  }

  Future<void> key(String code) => shell('input keyevent $code');

  Future<void> start() => shell('am start -W -n $applicationId/.MainActivity');

  // Leaves the app and ends its process. Unlike a force stop, this keeps what is planned.
  Future<void> close() async {
    await key('HOME');
    await shell('sleep 2; am kill $applicationId');
  }

  Future<void> openShade() => shell('cmd statusbar expand-notifications');

  Future<void> closeShade() => shell('cmd statusbar collapse');

  Future<List<Shown>> notifications() async {
    final report = await shell('dumpsys notification --noredact');
    return [
      for (final record in report.split('NotificationRecord(').skip(1))
        if (record.split('\n').first.contains('pkg=$applicationId '))
          (
            title:
                RegExp(r'android\.title=String \((.*)\)')
                    .firstMatch(record)?[1] ??
                '',
            text:
                RegExp(r'android\.text=String \((.*)\)')
                    .firstMatch(record)?[1] ??
                '',
            buttons: [
              for (final match in RegExp(
                r'\[\d+\] "([^"]+)" ->',
              ).allMatches(record))
                match[1]!,
            ],
            posted: DateTime.fromMillisecondsSinceEpoch(
              int.parse(
                RegExp(r'mCreationTimeMs=(\d+)').firstMatch(record)?[1] ?? '0',
              ),
            ),
          ),
    ];
  }

  Future<Shown?> notification(String title) async => (await notifications())
      .where((shown) => shown.title == title)
      .firstOrNull;

  Future<Shown> waitForNotification(String title, {required Duration limit}) =>
      waitFor('notification "$title"', () => notification(title), limit: limit);

  Future<void> waitForNoNotification(
    String title, {
    Duration limit = const Duration(seconds: 20),
  }) => waitFor(
    'end of notification "$title"',
    () async => await notification(title) == null ? true : null,
    limit: limit,
  );

  // The exact moments of the alarms that Android holds for the app.
  Future<List<DateTime>> alarms() async {
    final report = await shell('dumpsys alarm');
    return [
      for (final match in RegExp(
        'Alarm\\{\\w+ type \\d+ (?:origWhen|when) (\\d+) [^}]*${RegExp.escape(applicationId)}\\}',
      ).allMatches(report))
        DateTime.fromMillisecondsSinceEpoch(int.parse(match[1]!), isUtc: true),
    ];
  }

  // The activity in front, such as ".../.AlarmActivity".
  Future<String> front() async {
    final report = await shell('dumpsys activity activities');
    return RegExp(
          r'(?:topResumedActivity|mResumedActivity)[=:] ?ActivityRecord\{\S+ \S+ (\S+)',
        ).firstMatch(report)?[1] ??
        '';
  }

  Future<bool> isLocked() async =>
      (await shell('dumpsys window')).contains('isKeyguardShowing=true');

  Future<bool> isAlarmSounding() async => (await shell('dumpsys audio'))
      .split('\n')
      .any(
        (line) =>
            line.contains('state:started') && line.contains('USAGE_ALARM'),
      );
}
