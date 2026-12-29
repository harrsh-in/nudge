import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/http_client.dart';
import 'package:nudge/core/internet.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/reminder.dart';
import 'package:nudge/core/sync/app_in_front.dart';
import 'package:nudge/core/sync/sync_in_background.dart';
import 'package:nudge/core/sync/sync_triggers.dart';
import 'package:nudge/features/download/download_screen.dart';

import 'fake_phone.dart';
import 'fake_server.dart';
import 'habit_fixtures.dart';
import 'pump_account.dart';
import 'pump_today.dart' show hideApp, loadDatabase, resumeApp, tapAndLoad;
import 'test_database.dart';

void main() {
  // By type, as the title says when it does not work.
  final screen = find.byType(DownloadScreen);

  // Logged in, with no data of the account yet and no internet.
  Future<ProviderContainer> pumpOffline(WidgetTester tester) async {
    final container = await pumpAccount(tester, isLoggedIn: true, locks: true);
    fakeServer.isReachable = false;
    container.listen(syncTriggersProvider, (_, _) {});
    await loadDatabase(tester);
    return container;
  }

  testWidgets('nothing else shows until the first download ends', (
    tester,
  ) async {
    await pumpOffline(tester);
    expect(
      find.descendant(
        of: find.byType(DownloadScreen),
        matching: find.text(AuthFailure.offline.message),
      ),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screen, findsOneWidget);

    fakeServer.isReachable = true;
    await tapAndLoad(tester, find.text('Try again'));
    expect(screen, findsNothing);
  });

  testWidgets('it says how far back the data has come', (tester) async {
    await pumpAccount(tester, isLoggedIn: true, locks: true);
    await tester.runAsync(
      () => accountDatabase
          .into(accountDatabase.syncOwners)
          .insert(
            SyncOwnersCompanion.insert(
              userId: testAccount.userId,
              change: 1,
              missingBefore: const Value('2025-03-12'),
            ),
          ),
    );
    await loadDatabase(tester);
    expect(find.text('Everything since Mar 12, 2025 is here'), findsOneWidget);
  });

  testWidgets('the lines run on their own, and take a new theme', (
    tester,
  ) async {
    await pumpAccount(tester, isLoggedIn: true, locks: true);
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pump(dashDuration ~/ 2);
    expect(screen, findsOneWidget);
  });

  testWidgets('with no internet a cross cuts the link at once', (tester) async {
    await pumpAccount(tester, isLoggedIn: true, locks: true);
    final cross = inside(DownloadScreen, find.byIcon(Icons.close));
    expect(cross, findsNothing);

    await setOnline(tester, isOnline: false);
    expect(cross, findsOneWidget);
    expect(find.text('Could not get your data'), findsOneWidget);
    expect(inside(DownloadScreen, find.text(noInternetLabel)), findsOneWidget);
    expect(isButtonOn(tester, find.text('Try again')), isFalse);
  });

  testWidgets('a log out leaves the data of the phone', (tester) async {
    final container = await pumpOffline(tester);
    await addHabit(tester);
    await setOnline(tester, isOnline: false);
    await tapAndLoad(tester, find.text('Log out and use offline'));
    expect(screen, findsNothing);
    expect(container.read(accountProvider).value, isNull);
    expect(await countItems(tester), 1);
  });

  testWidgets('a hidden app leaves the download to the background task', (
    tester,
  ) async {
    await pumpOffline(tester);
    hideApp(tester);
    expect(fakePhone.argumentsOf('registerOneOffTask'), ['sync']);
    fakeServer
      ..isReachable = true
      ..requests.clear();
    await tester.pump(const Duration(minutes: 1));
    expect(fakeServer.requests, isEmpty);

    resumeApp(tester);
    await loadDatabase(tester);
    expect(screen, findsNothing);
  });

  testWidgets('a hidden app hands over only what is not sent', (tester) async {
    await pumpAccount(tester, isLoggedIn: true, syncs: true);
    await tester.pump(syncDelay);
    hideApp(tester);
    await loadDatabase(tester);
    expect(fakePhone.argumentsOf('registerOneOffTask'), isEmpty);
    resumeApp(tester);
    await loadDatabase(tester);
    fakeServer.isReachable = false;
    await addHabit(tester);
    hideApp(tester);
    await loadDatabase(tester);
    expect(fakePhone.argumentsOf('registerOneOffTask'), ['sync']);
  });

  test('the daily background task plans the days further', () async {
    // The last day planned by the task run on [now]. Far ahead, as the plugin compares with the real clock.
    Future<DateTime> lastPlanned(DateTime now) async {
      final database = memoryDatabase();
      await database
          .into(database.actions)
          .insert(habitItem(time: '09:00').copyWith(reminder: Reminder.alarm));
      await withClock(
        Clock.fixed(now),
        () => finishSync(databaseContainer(database)),
      );
      return fakePhone.planned
          .map((notification) => notification.day)
          .reduce((last, day) => day.isAfter(last) ? day : last);
    }

    expect(await lastPlanned(DateTime(2099, 1, 1, 8)), DateTime(2099, 1, 30));
    expect(await lastPlanned(DateTime(2099, 1, 6, 8)), DateTime(2099, 2, 4));
  });

  test('the background task says whether it finished', () async {
    fakePhone.stored['account'] = jsonEncode(testAccount);
    final server = FakeServer();
    Future<bool> run() async {
      final container = databaseContainer(memoryDatabase(), [
        httpClientProvider.overrideWithValue(server.client),
      ]);
      return finishSync(container);
    }

    expect(await run(), isTrue);
    expect(server.requests, isNotEmpty);
    expect(server.planReads, isNotEmpty);
    server.isReachable = false;
    expect(await run(), isFalse);
    // In front, the app does it.
    setAppInFront(isInFront: true);
    addTearDown(() => setAppInFront(isInFront: false));
    server.requests.clear();
    server.planReads.clear();
    expect(await run(), isTrue);
    expect([...server.requests, ...server.planReads], isEmpty);
  });
}
