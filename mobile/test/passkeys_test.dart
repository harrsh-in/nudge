import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/app_icons.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/core/sync/sync_provider.dart';
import 'package:nudge/core/widgets/dialog_frame.dart';
import 'package:nudge/features/account/log_in_screen.dart';
import 'package:nudge/features/account/login_code_screen.dart';
import 'package:nudge/features/account/passkeys_screen.dart';

import 'fake_phone.dart';
import 'fake_server.dart';
import 'pump_account.dart';
import 'pump_today.dart'
    show loadDatabase, sidewaysPhone, tapAndSettle, useLargeText;

const _listPath = '/passkey/list-user-passkeys';
const _startAddPath = '/passkey/generate-register-options';
const _addPath = '/passkey/verify-registration';
const _startLoginPath = '/passkey/generate-authenticate-options';
const _loginPath = '/passkey/verify-authentication';
const _deletePath = '/passkey/delete-passkey';
const _logInPath = '/sign-in/email';
// What the app tells the password manager about a passkey the server no longer knows.
String _forgotten(String credentialId) =>
    '{"rpId":"nudge.harrsh.com","credentialId":"$credentialId"}';

const _cookie = '__Secure-better-auth.better-auth-passkey=challenge.signature';
const _options = '{"challenge":"abc"}';
const _newToken = 'new.token';

final _optionsAnswer = Response(
  _options,
  200,
  headers: {'set-cookie': '$_cookie; Max-Age=300; Path=/; HttpOnly'},
);

final _listAnswer = Response(
  jsonEncode([
    {
      'id': 'saved-1',
      'credentialID': 'credential-1',
      'name': 'Google Password Manager',
      'createdAt': '2026-12-20T10:00:00.000Z',
    },
  ]),
  200,
);

Response _loginAnswer({String? userId}) => Response(
  jsonEncode({
    'user': {
      'id': userId ?? testAccount.userId,
      'name': testName,
      'email': testEmail,
    },
  }),
  200,
  headers: {'set-auth-token': _newToken},
);

void main() {
  Future<ProviderContainer> openPasskeys(
    WidgetTester tester, {
    bool hasSaved = true,
  }) async {
    final container = await pumpAccount(tester, isLoggedIn: true);
    fakeServer.answers[_listPath] = hasSaved
        ? _listAnswer
        : Response('[]', 200);
    fakeServer.answers[_startAddPath] = _optionsAnswer;
    fakeServer.answers[_startLoginPath] = _optionsAnswer;
    await openAccountPage(tester, ['Passkeys']);
    return container;
  }

  Future<void> openLoggedOut(WidgetTester tester) async {
    await pumpAccount(tester);
    fakeServer.answers[_startLoginPath] = _optionsAnswer;
    await tapSetting(tester, 'Log in');
  }

  String? tokenOf(ProviderContainer container) =>
      container.read(accountProvider).value?.token;

  testWidgets('lists the passkeys and adds one', (tester) async {
    await openPasskeys(tester, hasSaved: false);
    await submit(tester);
    expect(fakePhone.passkeyRequests, [_options]);
    final request = fakeServer.requests.firstWhere(
      (request) => request.url.path.endsWith(_addPath),
    );
    expect(request.body, '{"response":$passkeyAnswer}');
    expect(request.headers['cookie'], _cookie);
    expect(request.headers['origin'], 'https://api-nudge.harrsh.com');
    expect(request.headers['authorization'], testBearer);
    // The list is read again, with no cookie: that one goes with the next request only.
    final reads = fakeServer.requests.where(
      (sent) => sent.url.path.endsWith(_listPath),
    );
    expect(reads, hasLength(2));
    expect(reads.last.headers, isNot(contains('cookie')));
  });

  testWidgets('replaces the old one only after a yes', (tester) async {
    await openPasskeys(tester);
    expect(find.text('Google Password Manager'), findsOneWidget);
    expect(find.text('Dec 20, 2026'), findsOneWidget);
    expect(find.text('Add passkey'), findsNothing);

    await submit(tester);
    await tapAndSettle(tester, find.text('Cancel'));
    expect(fakePhone.passkeyRequests, isEmpty);

    await submit(tester);
    await tapAndSettle(tester, find.text('Replace'));
    expect(fakePhone.passkeyRequests, [_options, _forgotten('credential-1')]);
  });

  testWidgets('a closed dialog says nothing, a failed one says why', (
    tester,
  ) async {
    await openPasskeys(tester, hasSaved: false);
    fakePhone.passkeyError = 'cancelled';
    await submit(tester);
    for (final failure in AuthFailure.values) {
      expect(find.text(failure.message), findsNothing);
    }
    for (final (code, failure) in [
      ('passkeyExists', AuthFailure.passkeyExists),
      ('somethingNew', AuthFailure.passkeyFailed),
    ]) {
      fakePhone.passkeyError = code;
      await submit(tester);
      expect(find.text(failure.message), findsOneWidget);
    }
    expect(
      fakeServer.requests.where((sent) => sent.url.path.endsWith(_addPath)),
      isEmpty,
    );
  });

  testWidgets('deletes one by its trash icon, only after a yes', (
    tester,
  ) async {
    await openPasskeys(tester);
    // Red, as every delete.
    expect(
      tester.widget<Icon>(find.byIcon(deleteIcon)).color,
      AppColors.light.failed,
    );
    await tapAndSettle(tester, find.text('Google Password Manager'));
    expect(find.byType(DialogFrame), findsNothing);
    await tapAndSettle(tester, find.byIcon(deleteIcon));
    await tapAndSettle(tester, find.text('Cancel'));
    expect(
      fakeServer.log.where((line) => line.startsWith(_deletePath)),
      isEmpty,
    );

    fakeServer.answers[_listPath] = Response('[]', 200);
    await tapAndSettle(tester, find.byIcon(deleteIcon));
    await tapAndSettle(tester, find.text('Delete'));
    expect(fakeServer.log, contains('$_deletePath {"id":"saved-1"}'));
    expect(fakePhone.passkeyRequests, [_forgotten('credential-1')]);
    expect(find.text('Google Password Manager'), findsNothing);
  });

  testWidgets('a password manager that cannot remove one says nothing', (
    tester,
  ) async {
    await openPasskeys(tester);
    fakePhone.passkeyError = 'passkeyNotRemoved';
    fakeServer.answers[_listPath] = Response('[]', 200);
    await tapAndSettle(tester, find.byIcon(deleteIcon));
    await tapAndSettle(tester, find.text('Delete'));
    expect(find.text('Google Password Manager'), findsNothing);
    for (final failure in AuthFailure.values) {
      expect(find.text(failure.message), findsNothing);
    }
  });

  testWidgets('a list that cannot be read offers another try', (tester) async {
    await pumpAccount(tester, isLoggedIn: true);
    fakeServer.answers[_listPath] = Response('{}', 200);
    await openAccountPage(tester, ['Passkeys']);
    expect(find.text('Could not load your data.'), findsOneWidget);

    fakeServer.answers[_listPath] = _listAnswer;
    await tapAndSettle(tester, find.text('Try again'));
    expect(find.text('Google Password Manager'), findsOneWidget);
  });

  // Tries to add one with an old login, which leads to the page that logs in again.
  Future<ProviderContainer> reachLogInAgain(WidgetTester tester) async {
    final container = await openPasskeys(tester, hasSaved: false);
    fakeServer.answers[_startAddPath] = refusal('SESSION_NOT_FRESH', 403);
    await submit(tester);
    expect(find.byType(LogInScreen), findsOneWidget);
    expect(find.textContaining('new login as $testEmail'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
    expect(find.text('Forgot your password?'), findsNothing);
    expect(find.textContaining('Sign up'), findsNothing);
    return container;
  }

  testWidgets('an old login logs in again with the password', (tester) async {
    final container = await reachLogInAgain(tester);
    await addHabit(tester);
    fakeServer.answers[_logInPath] = _loginAnswer();
    await type(tester, field('Password'), testPassword);
    await submit(tester);

    expect(find.byType(LogInScreen), findsNothing);
    expect(find.byType(PasskeysScreen), findsOneWidget);
    expect(tokenOf(container), _newToken);
    expect(await countItems(tester), 1);
  });

  // The server ends the old login before the new one reaches the phone.
  testWidgets('a sync refused during a login again erases nothing', (
    tester,
  ) async {
    final container = await reachLogInAgain(tester);
    await syncNow(tester, container);
    await addHabit(tester);
    await type(tester, field('Password'), testPassword);
    final answer = Completer<void>();
    fakeServer
      ..delay = answer.future
      ..answers[_logInPath] = _loginAnswer();
    await submitAndWait(tester);
    fakeServer
      ..delay = Future.value()
      ..answers['/sync/pull'] = refusal('UNAUTHORIZED', 401);
    container.read(syncProvider.notifier).sync().ignore();
    await pumpFrames(tester);
    fakeServer.answers.remove('/sync/pull');
    answer.complete();
    await loadDatabase(tester);

    expect(tokenOf(container), _newToken);
    expect(await countItems(tester), 1);
  });

  testWidgets('a login again with two-step goes back past the code', (
    tester,
  ) async {
    final container = await reachLogInAgain(tester);
    fakeServer.answers[_logInPath] = codeNeededAnswer;
    await type(tester, field('Password'), testPassword);
    await submit(tester);
    expect(find.byType(LoginCodeScreen), findsOneWidget);
    fakeServer.answers['/two-factor/verify-totp'] = _loginAnswer();
    await type(tester, codeField, '123456');

    expect(find.byType(LoginCodeScreen), findsNothing);
    expect(find.byType(LogInScreen), findsNothing);
    expect(find.byType(PasskeysScreen), findsOneWidget);
    expect(tokenOf(container), _newToken);
  });

  testWidgets('a login again refuses a passkey of another account', (
    tester,
  ) async {
    final container = await reachLogInAgain(tester);
    fakeServer.answers[_loginPath] = _loginAnswer(userId: 'user-2');
    await tapAndSettle(tester, find.text('Log in with passkey'));
    expect(find.text(AuthFailure.otherAccount.message), findsOneWidget);
    expect(tokenOf(container), testToken);

    fakeServer.answers[_loginPath] = _loginAnswer();
    await tapAndSettle(tester, find.text('Log in with passkey'));
    expect(find.byType(PasskeysScreen), findsOneWidget);
    expect(tokenOf(container), _newToken);
  });

  testWidgets('logs in with a passkey', (tester) async {
    await openLoggedOut(tester);
    fakePhone.passkeyError = 'noPasskey';
    await tapAndSettle(tester, find.text('Log in with passkey'));
    expect(find.text(AuthFailure.noPasskey.message), findsOneWidget);

    fakePhone.passkeyError = null;
    fakeServer.answers[_loginPath] = refusal('PASSKEY_NOT_FOUND', 401);
    await tapAndSettle(tester, find.text('Log in with passkey'));
    expect(find.text(AuthFailure.passkeyUnknown.message), findsOneWidget);
    expect(fakePhone.passkeyRequests.last, _forgotten('passkey'));

    fakeServer.answers[_loginPath] = loggedInAnswer;
    await tapAndSettle(tester, find.text('Log in with passkey'));
    expect(find.byType(LogInScreen), findsNothing);
    expect(find.text('Account'), findsOneWidget);
    expect(fakeServer.requests.last.headers['cookie'], _cookie);
  });

  testWidgets('an old phone shows nothing about passkeys', (tester) async {
    fakePhone.hasPasskeys = false;
    await openLoggedOut(tester);
    expect(find.text('Log in with passkey'), findsNothing);
    final router = ProviderScope.containerOf(
      tester.element(find.byType(LogInScreen)),
    ).read(routerProvider);
    router.goNamed(AppRoute.settings.name);
    await tester.pumpAndSettle();
  });

  testWidgets('the account of an old phone has no passkey row', (tester) async {
    fakePhone.hasPasskeys = false;
    await pumpAccount(tester, isLoggedIn: true);
    await openAccountPage(tester);
    expect(find.text('Passkeys'), findsNothing);
  });

  for (final size in [const Size(360, 640), sidewaysPhone]) {
    testWidgets('the passkeys fit large text on $size', (tester) async {
      await openPasskeys(tester);
      useLargeText(tester, size: size);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byIcon(deleteIcon));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.byIcon(deleteIcon));
      expect(find.byType(DialogFrame), findsOneWidget);
    });
  }
}
