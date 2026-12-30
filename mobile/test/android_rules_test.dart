import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/app_name.dart';

// What Android is told about the app. The rules are in the memories `mobile` and `notifications`.
String _read(String path) => File('android/app/$path').readAsStringSync();

void main() {
  final manifest = _read('src/main/AndroidManifest.xml');
  // Each tag with its attributes, without the comments between them.
  List<String> tags(String name) => [
    for (final match in RegExp('<$name\\b[^>]*>').allMatches(manifest))
      match[0]!,
  ];
  // The activities with all that is inside them.
  final activities = [
    for (final match in RegExp(
      r'<activity\b.*?</activity>',
      dotAll: true,
    ).allMatches(manifest))
      match[0]!,
  ];

  test('nothing of the phone goes to a backup or a new phone', () {
    expect(tags('application').single, contains('android:allowBackup="false"'));
    final rules = _read('src/main/res/xml/data_extraction_rules.xml');
    for (final way in ['cloud-backup', 'device-transfer']) {
      expect(
        RegExp('<$way>(.*?)</$way>', dotAll: true).firstMatch(rules)?[1],
        allOf(contains('domain="root"'), isNot(contains('<include'))),
        reason: way,
      );
    }
  });

  test('another app can open no screen by an address', () {
    expect(activities, hasLength(3));
    // The third is the theme screen of the widget, which is not one of Flutter.
    for (final activity in activities.take(2)) {
      expect(
        activity,
        matches(
          RegExp(r'flutter_deeplinking_enabled"\s+android:value="false"'),
        ),
      );
    }
    expect(manifest, isNot(contains('android:scheme="nudge"')));
    for (final activity in activities) {
      expect(activity, isNot(contains('android.intent.action.VIEW')));
    }
  });

  test('the widget is out of reach of other apps, with no timer', () {
    final parts = [
      ...tags('receiver'),
      ...tags('activity'),
    ].where((tag) => tag.toLowerCase().contains('widget'));
    // The widget, its taps and theme screen, and the two receivers of home_widget.
    expect(parts, hasLength(5));
    expect(parts, everyElement(contains('android:exported="false"')));
    expect(
      _read('src/main/res/xml/nudge_widget_info.xml'),
      contains('android:updatePeriodMillis="0"'),
    );
  });

  test('only the alarm screen shows over the lock screen, and only for us', () {
    final [main, alarm, _] = activities;
    expect(alarm, contains('android:name=".AlarmActivity"'));
    expect(alarm, contains('android:exported="false"'));
    expect(alarm, contains('android:showWhenLocked="true"'));
    expect(main, isNot(contains('showWhenLocked')));
    expect(manifest.split('android:exported="true"'), hasLength(2));
  });

  test('reminders may ring at the exact minute', () {
    expect(manifest, contains('android.permission.USE_EXACT_ALARM'));
    expect(
      tags('uses-permission')
          .singleWhere((tag) => tag.contains('SCHEDULE_EXACT_ALARM')),
      contains('android:maxSdkVersion="32"'),
    );
  });

  test('no usage data starts on its own, and no advertising ID is read', () {
    expect(
      manifest,
      matches(
        RegExp(r'com\.posthog\.posthog\.AUTO_INIT"\s+android:value="false"'),
      ),
    );
    expect(manifest, isNot(contains('AD_ID')));
  });

  test('only this computer is reached without HTTPS', () {
    final rules = _read('src/main/res/xml/network_security_config.xml');
    expect(rules.split('cleartextTrafficPermitted="true"'), hasLength(2));
    expect(
      [
        for (final match in RegExp('<domain [^>]*>([^<]+)<').allMatches(rules))
          match[1],
      ],
      ['localhost'],
    );
  });

  test('the phone shows the name of the app, under the id of Google Play', () {
    expect(
      _read('src/main/res/values/strings.xml'),
      contains('<string name="app_name">$appName</string>'),
    );
    expect(
      tags('application').single,
      contains('android:label="@string/app_name"'),
    );
    expect(
      _read('build.gradle.kts'),
      contains('applicationId = "$applicationId"'),
    );
  });
}
