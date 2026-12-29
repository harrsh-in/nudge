import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/pro/pro_provider.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/core/save_or_tell.dart';
import 'package:nudge/core/sync/sync_provider.dart';
import 'package:nudge/core/widgets/dialog_frame.dart';
import 'package:nudge/features/account/account_screen.dart';
import 'package:nudge/features/account/change_email_screen.dart';
import 'package:nudge/features/account/change_password_screen.dart';
import 'package:nudge/features/account/delete_account_screen.dart';
import 'package:nudge/features/settings/settings_screen.dart';

import 'fake_phone.dart';
import 'fake_server.dart';
import 'pump_account.dart';
import 'pump_today.dart'
    show hideApp, loadDatabase, sidewaysPhone, tapAndSettle, useLargeText;

const _deletePath = '/delete-user';
const _passwordPath = '/change-password';
const _newEmail = 'new@example.com';
const _newPassword = 'Second-password-2';
const _erased = 'Account erased from our server';

// The answer to a password change.
final _newTokenAnswer = Response(
  '{}',
  200,
  headers: {'set-auth-token': 'new.token'},
);

void main() {
  // Logs in and opens the page that [rows] lead to, from the menu of the account.
  Future<ProviderContainer> openPage(
    WidgetTester tester, [
    List<String> rows = const [],
  ]) async {
    final container = await pumpAccount(tester, isLoggedIn: true);
    await openAccountPage(tester, rows);
    return container;
  }

  Future<ProviderContainer> openPassword(WidgetTester tester) =>
      openPage(tester, ['Password']);

  Future<ProviderContainer> openDelete(WidgetTester tester) async {
    final container = await openPage(tester, ['Delete account']);
    expect(find.textContaining('for good'), findsOneWidget);
    expect(find.text('STAYS ON THIS PHONE'), findsOneWidget);
    return container;
  }

  Future<void> fillNewPassword(WidgetTester tester) async {
    await type(tester, field('Current password'), testPassword);
    await type(tester, field('New password'), _newPassword);
    await type(tester, field('Confirm new password'), _newPassword);
  }

  Account? accountOf(ProviderContainer container) =>
      container.read(accountProvider).value;

  // The pages of the account are gone, and the account with them.
  void expectLoggedOut(ProviderContainer container) {
    expect(accountOf(container), isNull);
    expect(find.byType(DeleteAccountScreen), findsNothing);
    expect(find.byType(AccountScreen), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  testWidgets('the account page is a list with no form', (tester) async {
    await openPage(tester);
    for (final text in [testName, testEmail, 'Password', 'Delete account']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.byType(TextField), findsNothing);
    expect(submitButton, findsNothing);
    // Red, as what deletes (user choice).
    expect(
      tester.widget<Text>(find.text('Delete account')).style?.color,
      AppColors.light.failed,
    );
  });

  testWidgets('deleting with a renewing plan says it stops, with no refund', (
    tester,
  ) async {
    fakePhone.plan = monthlyPro(DateTime(2099), isRenewing: true);
    await openDelete(tester);

    expect(find.textContaining('nothing is refunded'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(submitButton)
          .style
          ?.backgroundColor
          ?.resolve({}),
      AppColors.light.failed,
    );
  });

  testWidgets('the name changes on its own', (tester) async {
    final container = await openPage(tester);
    await tapAndSettle(tester, find.text(testName));
    await type(tester, field('Name'), ' ');
    await tapAndSettle(tester, find.text('Save'));
    expect(find.text('Enter your name.'), findsOneWidget);
    await type(tester, field('Name'), ' Asha P ');
    await tapAndSettle(tester, find.text('Save'));

    expect(find.byType(DialogFrame), findsNothing);
    expect(find.text('Asha P'), findsOneWidget);
    expect(fakeServer.log, ['/update-user {"name":"Asha P"}']);
    container.invalidate(accountProvider);
    expect((await container.read(accountProvider.future))?.name, 'Asha P');
  });

  testWidgets('the email changes with a code from the new one', (tester) async {
    await openPage(tester);
    await tapAndSettle(tester, find.text(testEmail));
    await type(tester, field('New email'), 'new@example');
    await submit(tester);
    expect(find.text('Check your email address.'), findsOneWidget);
    await type(tester, field('New email'), testEmail.toUpperCase());
    expect(find.text('This is your email already.'), findsOneWidget);
    await type(tester, field('New email'), _newEmail);
    fakeServer.answers['/email-otp/request-email-change'] = refusal(
      'USER_ALREADY_EXISTS',
      422,
    );
    await submit(tester);
    expect(find.text(AuthFailure.emailTaken.message), findsOneWidget);

    fakeServer.answers.clear();
    await submit(tester);
    await tapAndSettle(tester, find.text('Send a new code'));
    expect(find.textContaining('New code sent.'), findsOneWidget);
    await type(tester, codeField, '123456');

    expect(find.byType(ChangeEmailScreen), findsNothing);
    expect(find.text(_newEmail), findsOneWidget);
    const sendCode =
        '/email-otp/request-email-change {"newEmail":"$_newEmail"}';
    expect(fakeServer.log, [
      sendCode,
      sendCode,
      sendCode,
      '/email-otp/change-email {"newEmail":"$_newEmail","otp":"123456"}',
    ]);
    for (final request in fakeServer.requests) {
      expect(request.headers['authorization'], testBearer);
    }
  });

  testWidgets('the password needs the current one and a repeat', (
    tester,
  ) async {
    final container = await openPassword(tester);
    for (final (label, text, problem) in [
      ('Current password', testPassword, 'Enter your password.'),
      ('New password', _newPassword, '8 to 128 characters'),
      ('Confirm new password', _newPassword, 'The new passwords do not match.'),
    ]) {
      await submit(tester);
      expect(find.text(problem), findsOneWidget);
      expect(fakeServer.requests, isEmpty);
      await type(tester, field(label), text);
    }
    fakeServer.answers[_passwordPath] = refusal('INVALID_PASSWORD');
    await submit(tester);
    expect(find.text(AuthFailure.wrongPassword.message), findsOneWidget);

    fakeServer.answers[_passwordPath] = _newTokenAnswer;
    await submit(tester);
    expect(find.text('Password changed'), findsOneWidget);
    await tapAndSettle(tester, find.text('OK'));
    expect(find.byType(ChangePasswordScreen), findsNothing);
    // The server ended the old login.
    expect(accountOf(container)?.token, 'new.token');
    expect(
      fakeServer.log.last,
      '$_passwordPath {"currentPassword":"$testPassword","newPassword":"$_newPassword","revokeOtherSessions":true}',
    );
  });

  testWidgets('a leaked password is only a warning on a change', (
    tester,
  ) async {
    final container = await openPassword(tester);
    await fillNewPassword(tester);
    fakeServer.answers[_passwordPath] = _newTokenAnswer;
    await submitLeaked(tester);
    expect(accountOf(container)?.token, 'new.token');
    // The choice goes with that one request, and is not kept.
    expect(
      [
        for (final request in fakeServer.requests)
          if (request.url.path.endsWith(_passwordPath))
            request.headers['x-accept-leaked-password'],
      ],
      [null, 'true'],
    );
  });

  testWidgets('back waits while a new password is sent', (tester) async {
    final container = await openPassword(tester);
    await fillNewPassword(tester);
    final answer = Completer<void>();
    fakeServer
      ..delay = answer.future
      ..answers[_passwordPath] = _newTokenAnswer;
    await submitAndWait(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ChangePasswordScreen), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(accountOf(container)?.token, 'new.token');
  });

  // The server ends the old login before the new one reaches the phone.
  for (final (name, path, ask) in [
    (
      'a sync',
      '/sync/pull',
      (ProviderContainer container) =>
          container.read(syncProvider.notifier).sync(),
    ),
    (
      'a read of the plan',
      planPath,
      (ProviderContainer container) =>
          container.read(entitlementProvider.notifier).refresh(),
    ),
  ]) {
    testWidgets('$name refused during a password change erases nothing', (
      tester,
    ) async {
      final container = await openPassword(tester);
      await syncNow(tester, container);
      await addHabit(tester);
      await fillNewPassword(tester);
      final answer = Completer<void>();
      fakeServer
        ..delay = answer.future
        ..answers[_passwordPath] = _newTokenAnswer;
      await submitAndWait(tester);
      fakeServer
        ..delay = Future.value()
        ..answers[path] = refusal('UNAUTHORIZED', 401);
      ask(container).ignore();
      await pumpFrames(tester);
      fakeServer.answers.remove(path);
      answer.complete();
      await loadDatabase(tester);

      expect(accountOf(container)?.token, 'new.token');
      expect(await countItems(tester), 1);
      expect(find.text(AuthFailure.loggedOut.message), findsNothing);
    });
  }

  testWidgets('a hidden app hands over only after a password change', (
    tester,
  ) async {
    await pumpAccount(tester, isLoggedIn: true, syncs: true);
    await openAccountPage(tester, ['Password']);
    final answer = Completer<void>();
    fakeServer.delay = answer.future;
    await addHabit(tester);
    await fillNewPassword(tester);
    await submitAndWait(tester);
    hideApp(tester);
    await pumpFrames(tester);
    expect(fakePhone.argumentsOf('registerOneOffTask'), isEmpty);

    fakeServer.isReachable = false;
    answer.complete();
    await loadDatabase(tester);
    expect(fakePhone.argumentsOf('registerOneOffTask'), ['sync']);
  });

  testWidgets('the account is deleted only with the right password', (
    tester,
  ) async {
    final container = await openDelete(tester);
    // Lifetime has nothing to stop.
    expect(find.textContaining('nothing is refunded'), findsNothing);
    // Without a password nothing is sent.
    await submit(tester);
    expect(fakeServer.requests, isEmpty);
    expect(find.text('Enter your password.'), findsOneWidget);

    await type(tester, field('Password'), testPassword);
    fakeServer.answers[_deletePath] = refusal('INVALID_PASSWORD');
    await submit(tester);
    expect(find.text(AuthFailure.wrongPassword.message), findsOneWidget);
    expect(accountOf(container), isNotNull);

    fakeServer.answers.clear();
    await submit(tester);
    expectLoggedOut(container);
    expect(fakePhone.stored, isNot(contains('entitlement')));
    expect(find.text(_erased), findsOneWidget);
    expect(fakeServer.log.last, '$_deletePath {"password":"$testPassword"}');
  });

  testWidgets('with no internet a dialog closes, with its keyboard', (
    tester,
  ) async {
    await openPage(tester);
    await tapAndSettle(tester, find.text(testName));
    await tester.showKeyboard(field('Name'));
    await setOnline(tester, isOnline: false);
    expect(find.byType(DialogFrame), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(offlinePage, findsOneWidget);
    expect(find.text('Email').hitTestable(), findsNothing);

    await setOnline(tester, isOnline: true);
    expect(find.byType(DialogFrame), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(fakeServer.requests, isEmpty);
  });

  testWidgets('back waits while the account is deleted', (tester) async {
    final container = await openDelete(tester);
    await type(tester, field('Password'), testPassword);
    final answer = Completer<void>();
    fakeServer.delay = answer.future;
    await submitAndWait(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DeleteAccountScreen), findsOneWidget);

    answer.complete();
    await tester.pumpAndSettle();
    expectLoggedOut(container);
    expect(find.text(_erased), findsOneWidget);
  });

  testWidgets('an ended login logs out here too, and says so', (tester) async {
    final container = await openDelete(tester);
    await type(tester, field('Password'), testPassword);
    fakeServer.answers[_deletePath] = refusal('UNAUTHORIZED', 401);
    await submit(tester);
    expectLoggedOut(container);
    expect(find.text(AuthFailure.loggedOut.message), findsOneWidget);
  });

  testWidgets('an account the phone cannot remove says so', (tester) async {
    await openDelete(tester);
    await type(tester, field('Password'), testPassword);
    fakePhone.canStore = false;
    await submit(tester);
    expect(find.text(saveFailedMessage), findsOneWidget);
  });

  for (final size in [const Size(360, 640), sidewaysPhone]) {
    testWidgets('the account pages fit large text on $size', (tester) async {
      final container = await pumpAccount(tester, isLoggedIn: true);
      useLargeText(tester, size: size);
      // A page that does not fit fails the test by itself.
      for (final route in [
        AppRoute.changePassword,
        AppRoute.changeEmail,
        AppRoute.deleteAccount,
        AppRoute.account,
      ]) {
        container.read(routerProvider).goNamed(route.name);
        await tester.pumpAndSettle();
      }
      await tapAndSettle(tester, find.text(testName));
      await tapAndSettle(tester, find.text('Cancel'));
    });
  }
}
