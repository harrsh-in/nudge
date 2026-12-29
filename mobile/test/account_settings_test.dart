import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/internet.dart';
import 'package:nudge/core/save_or_tell.dart';
import 'package:nudge/core/site_pages.dart';
import 'package:nudge/core/sync/sync_provider.dart';
import 'package:nudge/core/usage_data/consent.dart';
import 'package:nudge/core/usage_data/consent_provider.dart';
import 'package:nudge/core/widgets/dialog_frame.dart';
import 'package:nudge/core/widgets/page_row.dart';
import 'package:nudge/features/account/account_screen.dart';
import 'package:nudge/features/account/log_in_screen.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'fake_browser.dart';
import 'fake_phone.dart';
import 'fake_server.dart';
import 'pump_account.dart';
import 'pump_today.dart' show loadDatabase, tapAndLoad, useTallScreen;

void main() {
  double top(WidgetTester tester, String label) =>
      tester.getTopLeft(find.text(label)).dy;

  testWidgets('log in is the first entry, and leads to all the rest', (
    tester,
  ) async {
    await pumpAccount(tester);
    expect(top(tester, 'Log in'), lessThan(top(tester, 'Categories')));
    expect(find.textContaining('Sign up'), findsNothing);
    expect(find.text('Account'), findsNothing);

    await setOnline(tester, isOnline: false);
    expect(inside(PageRow, find.text(noInternetLabel)), findsOneWidget);
    await tapSetting(tester, 'Log in');
    expect(find.byType(LogInScreen), findsNothing);
    await setOnline(tester, isOnline: true);
    await tapSetting(tester, 'Log in');
    expect(find.byType(LogInScreen), findsOneWidget);
  });

  const lost = 'Log out and lose changes?';

  // Taps the row, and waits for the last sync.
  Future<void> askLogOut(WidgetTester tester) async {
    await scrollTo(tester, 'Log out');
    await tapAndLoad(tester, find.text('Log out'));
  }

  Future<void> confirm(WidgetTester tester) => tapAndLoad(
    tester,
    find.descendant(
      of: find.byType(DialogFrame),
      matching: find.text('Log out'),
    ),
  );

  testWidgets('a log out sends what is left, asks, then erases the phone', (
    tester,
  ) async {
    await pumpAccount(tester, isLoggedIn: true);
    await addHabit(tester);
    await askLogOut(tester);
    expect(find.text('Log out?'), findsOneWidget);
    expect(find.textContaining('stay in your account'), findsOneWidget);
    expect(find.textContaining('you need Nudge Pro'), findsOneWidget);
    expect(fakeServer.sync.rows('actions'), hasLength(1));
    await tapAndLoad(tester, find.text('Cancel'));
    expect(await countItems(tester), 1);

    // All is sent by now, so there is nothing to wait for.
    fakeServer.requests.clear();
    await askLogOut(tester);
    await confirm(tester);
    expect(await countItems(tester), 0);
    expect(fakeServer.log, ['/sign-out {}']);
    expect(find.text('Log out'), findsNothing);
  });

  testWidgets('a slow last sync shows, and asks only once', (tester) async {
    await pumpAccount(tester, isLoggedIn: true);
    final answer = Completer<void>();
    fakeServer.delay = answer.future;
    await askLogOut(tester);
    expect(find.text(syncingLabel), findsOneWidget);
    await tapAndLoad(tester, find.text('Log out'));
    answer.complete();
    await loadDatabase(tester);
    expect(find.text('Log out?'), findsOneWidget);
    expect(find.text(lost), findsNothing);
  });

  testWidgets('log out is last, works offline and tells the server', (
    tester,
  ) async {
    final container = await pumpAccount(tester, isLoggedIn: true);
    expect(top(tester, 'Account'), lessThan(top(tester, 'Categories')));
    expect(find.text('Log in'), findsNothing);
    fakeServer.isReachable = false;
    await setOnline(tester, isOnline: false);
    await tapSetting(tester, 'Account');
    expect(find.byType(AccountScreen), findsNothing);
    await scrollTo(tester, 'Log out');
    expect(top(tester, 'Log out'), greaterThan(top(tester, 'Version')));
    // Red, as every row that takes something away.
    expect(
      tester.widget<Text>(find.text('Log out')).style?.color,
      AppColors.light.failed,
    );
    await askLogOut(tester);
    expect(find.text(lost), findsOneWidget);
    expect(find.textContaining('you need Nudge Pro'), findsOneWidget);
    await confirm(tester);

    expect(find.text('Log out'), findsNothing);
    container.invalidate(accountProvider);
    expect(await container.read(accountProvider.future), isNull);
    expect(fakePhone.stored, isNot(contains('entitlement')));
    expect(fakeServer.log.last, '/sign-out {}');
    expect(fakeServer.requests.last.headers['authorization'], testBearer);
  });

  for (final (isLoggedIn, account, last) in [
    (false, 'Log in', <String>[]),
    (true, 'Account', ['Log out']),
  ]) {
    testWidgets('the sections and rows of "$account" come in their order', (
      tester,
    ) async {
      useTallScreen(tester);
      await pumpAccount(tester, isLoggedIn: isLoggedIn);

      final tops = [
        for (final label in [
          'ACCOUNT',
          account,
          'Nudge Pro',
          'GENERAL',
          'Categories',
          'Haptic feedback',
          'NOTIFICATIONS',
          'Notification Reminders',
          'Alarm Reminders',
          'Snooze',
          'Daily Overview',
          'APPEARANCE',
          'PRIVACY',
          usageDataLabel,
          privacyPolicyLabel,
          'ABOUT',
          'Send feedback',
          'Version',
          ...last,
        ])
          top(tester, label),
      ];
      expect(tops, [...tops]..sort());
      expect(find.text('Log out'), isLoggedIn ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('with no internet the privacy link and the switch stay on', (
    tester,
  ) async {
    final browser = FakeBrowser();
    UrlLauncherPlatform.instance = browser;
    final container = await pumpAccount(tester);
    await setOnline(tester, isOnline: false);

    await tapSetting(tester, privacyPolicyLabel);
    expect(browser.opened, ['https://nudge.harrsh.com/privacy']);
    await tapSetting(tester, usageDataLabel);
    expect(container.read(consentProvider), Consent.granted);
  });

  testWidgets('a log out the phone cannot keep says so', (tester) async {
    await pumpAccount(tester, isLoggedIn: true);
    fakePhone.canStore = false;
    await addHabit(tester);
    await askLogOut(tester);
    await confirm(tester);
    expect(find.text(saveFailedMessage), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
    expect(await countItems(tester), 1);
  });
}
