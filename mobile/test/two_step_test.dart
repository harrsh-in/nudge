import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/core/widgets/dialog_frame.dart';
import 'package:nudge/features/account/authenticator_screen.dart';
import 'package:nudge/features/account/backup_codes_screen.dart';
import 'package:nudge/features/account/log_in_screen.dart';
import 'package:nudge/features/account/login_code_screen.dart';
import 'package:nudge/features/account/two_step_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'fake_phone.dart';
import 'fake_server.dart';
import 'pump_account.dart';
import 'pump_today.dart' show sidewaysPhone, tapAndSettle, useLargeText;

const _logInPath = '/sign-in/email';
const _sessionPath = '/get-session';
const _enablePath = '/two-factor/enable';
const _disablePath = '/two-factor/disable';
const _codePath = '/two-factor/verify-totp';
const _backupPath = '/two-factor/verify-backup-code';
const _key = 'JBSWY3DPEHPK3PXP';
const _codes = ['abcde-12345', 'FGHIJ-67890'];
const _newCodes = ['kkkkk-11111', 'mmmmm-22222'];
const _viewPath = '/backup-codes';
const _makePath = '/two-factor/generate-backup-codes';
const _newToken = 'new.token';

Response _sessionAnswer({required bool isOn}) => Response(
  jsonEncode({
    'user': {'twoFactorEnabled': isOn},
  }),
  200,
);

final _setupAnswer = Response(
  jsonEncode({
    'method': 'totp',
    'totpURI': 'otpauth://totp/Nudge:$testEmail?secret=$_key&issuer=Nudge',
    'backupCodes': _codes,
  }),
  200,
);

Response _codesAnswer(List<String> codes) =>
    Response(jsonEncode({'backupCodes': codes}), 200);

final _newTokenAnswer = Response(
  '{}',
  200,
  headers: {'set-auth-token': _newToken},
);

void main() {
  String? copied;

  setUp(() => copied = null);

  // The clipboard of the phone.
  void takeCopies(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
  }

  Future<ProviderContainer> openTwoStep(
    WidgetTester tester, {
    required bool isOn,
  }) async {
    final container = await pumpAccount(tester, isLoggedIn: true);
    fakeServer.answers[_sessionPath] = _sessionAnswer(isOn: isOn);
    await openAccountPage(tester, ['Two-step verification']);
    return container;
  }

  // Goes on to the page with the key.
  Future<ProviderContainer> openAuthenticator(WidgetTester tester) async {
    final container = await openTwoStep(tester, isOn: false);
    fakeServer.answers[_enablePath] = _setupAnswer;
    await type(tester, field('Password'), testPassword);
    await submit(tester);
    takeCopies(tester);
    return container;
  }

  String? tokenOf(ProviderContainer container) =>
      container.read(accountProvider).value?.token;

  testWidgets('turns on with the key and its first code', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final container = await openAuthenticator(tester);
    expect(find.byType(AuthenticatorScreen), findsOneWidget);
    final qr = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is QrPainter,
    );
    expect(qr, findsOneWidget);
    // Dark on white also in the dark theme, as not every camera reads it the other way round.
    final box = tester.widget<Container>(
      find.ancestor(of: qr, matching: find.byType(Container)).first,
    );
    expect((box.decoration! as BoxDecoration).color, AppColors.light.surface);
    // The keyboard does not open on its own here.
    expect(tester.testTextInput.isVisible, isFalse);
    // Before the snackbars below, which would cover the button.
    await submit(tester);
    expect(find.text('Enter the 6 digits.'), findsOneWidget);

    await tapAndSettle(tester, find.text('Open authenticator app'));
    expect(fakePhone.authenticatorLinks.single, contains('secret=$_key'));
    fakePhone.hasAuthenticator = false;
    await tapAndSettle(tester, find.text('Open authenticator app'));
    expect(find.textContaining('No authenticator app'), findsOneWidget);
    await tapAndSettle(tester, find.text('Copy key'));
    expect(copied, _key);

    // A wrong code keeps the login, although its answer is a 401 too.
    fakeServer.answers[_codePath] = refusal('INVALID_CODE', 401);
    await type(tester, codeField, '000000');
    expect(find.text(AuthFailure.wrongAppCode.message), findsOneWidget);
    expect(tokenOf(container), testToken);

    fakeServer.answers[_codePath] = _newTokenAnswer;
    await type(tester, codeField, '123456');
    expect(find.byType(BackupCodesScreen), findsOneWidget);
    expect(tokenOf(container), _newToken);
    expect(
      fakeServer.log,
      containsAllInOrder([
        '$_enablePath {"password":"$testPassword"}',
        '$_codePath {"code":"123456"}',
      ]),
    );
  });

  testWidgets('the backup codes are not left without asking', (tester) async {
    await openAuthenticator(tester);
    fakeServer.answers[_codePath] = _newTokenAnswer;
    fakeServer.answers[_sessionPath] = _sessionAnswer(isOn: true);
    await type(tester, codeField, '123456');
    for (final code in _codes) {
      expect(find.text(code), findsOneWidget);
    }
    // Side by side.
    final [first, second] = [
      for (final code in _codes) tester.getCenter(find.text(code)),
    ];
    expect((first.dy, first.dx < second.dx), (second.dy, true));

    await tapAndSettle(tester, find.text('Done'));
    expect(find.byType(DialogFrame), findsOneWidget);
    await tapAndSettle(tester, find.text('Cancel'));
    await tapAndSettle(tester, find.byType(BackButton));
    await tapAndSettle(tester, find.text('Leave'));

    expect(find.byType(BackupCodesScreen), findsNothing);
    expect(find.byType(TwoStepScreen), findsOneWidget);
    expect(find.text('Disable two-step verification'), findsOneWidget);
    await tapAndSettle(tester, find.byType(BackButton));
    expect(find.text('On'), findsOneWidget);
  });

  testWidgets('copied backup codes are left at once', (tester) async {
    await openAuthenticator(tester);
    fakeServer.answers[_codePath] = _newTokenAnswer;
    await type(tester, codeField, '123456');
    await tapAndSettle(tester, find.text('Copy codes'));
    expect(copied, _codes.join('\n'));
    await tapAndSettle(tester, find.text('Done'));
    expect(find.byType(BackupCodesScreen), findsNothing);
    expect(find.byType(DialogFrame), findsNothing);
  });

  testWidgets('turns off with the password', (tester) async {
    final container = await openTwoStep(tester, isOn: true);
    fakeServer.answers[_disablePath] = refusal('INVALID_PASSWORD');
    await type(tester, field('Password'), testPassword);
    await submit(tester);
    expect(find.text(AuthFailure.wrongPassword.message), findsOneWidget);

    fakeServer.answers[_disablePath] = _newTokenAnswer;
    await tester.showKeyboard(field('Password'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(TwoStepScreen), findsNothing);
    expect(find.text('Two-step verification is disabled.'), findsOneWidget);
    expect(tokenOf(container), _newToken);
  });

  Future<void> openSavedCodes(WidgetTester tester) async {
    await pumpAccount(tester, isLoggedIn: true);
    fakeServer.answers[_sessionPath] = _sessionAnswer(isOn: true);
    takeCopies(tester);
    await openAccountPage(tester, ['Backup codes']);
  }

  testWidgets('the backup codes have a row only with two-step on', (
    tester,
  ) async {
    await pumpAccount(tester, isLoggedIn: true);
    fakeServer.answers[_sessionPath] = _sessionAnswer(isOn: false);
    await openAccountPage(tester);
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Backup codes'), findsNothing);
  });

  testWidgets('the password shows the unused codes, and makes new ones', (
    tester,
  ) async {
    await openSavedCodes(tester);
    fakeServer.answers[_viewPath] = refusal('INVALID_PASSWORD');
    await type(tester, field('Password'), testPassword);
    await submit(tester);
    expect(find.text(AuthFailure.wrongPassword.message), findsOneWidget);
    expect(find.text(_codes.first), findsNothing);

    fakeServer.answers[_viewPath] = _codesAnswer(_codes);
    await submit(tester);
    for (final code in _codes) {
      expect(find.text(code), findsOneWidget);
    }
    await tapAndSettle(tester, find.text('Copy codes'));
    expect(copied, _codes.join('\n'));

    fakeServer.answers[_makePath] = _codesAnswer(_newCodes);
    await submit(tester);
    await tapAndSettle(tester, find.text('Cancel'));
    expect(find.text(_newCodes.first), findsNothing);
    await submit(tester);
    await tapAndSettle(tester, find.text('Make new'));
    expect(find.text(_newCodes.first), findsOneWidget);
    expect(find.text(_codes.first), findsNothing);
    expect(fakeServer.log, [
      '$_viewPath {"password":"$testPassword"}',
      '$_viewPath {"password":"$testPassword"}',
      '$_makePath {"password":"$testPassword"}',
    ]);
  });

  testWidgets('with every code used, only new ones are offered', (
    tester,
  ) async {
    await openSavedCodes(tester);
    // An answer with no list is a problem of the server.
    await type(tester, field('Password'), testPassword);
    await submit(tester);
    expect(find.text(AuthFailure.server.message), findsOneWidget);

    fakeServer.answers[_viewPath] = _codesAnswer(const []);
    await submit(tester);
    expect(find.text('No codes left.'), findsOneWidget);
    expect(find.text('Copy codes'), findsNothing);
    expect(find.text('Make new codes'), findsOneWidget);
  });

  testWidgets('a state that cannot be read offers another try', (tester) async {
    await pumpAccount(tester, isLoggedIn: true);
    // The answer for an ended login.
    fakeServer.answers[_sessionPath] = Response('null', 200);
    await openAccountPage(tester, ['Two-step verification']);
    expect(find.text('Could not load your data.'), findsOneWidget);

    fakeServer.answers[_sessionPath] = Response('{}', 200);
    await tapAndSettle(tester, find.text('Try again'));
    expect(find.text('Could not load your data.'), findsOneWidget);
    fakeServer.answers[_sessionPath] = _sessionAnswer(isOn: false);
    await tapAndSettle(tester, find.text('Try again'));
    expect(find.text('Enable two-step verification'), findsOneWidget);
  });

  // Fills the log in page and gets asked for the code.
  Future<void> reachCode(WidgetTester tester) async {
    await pumpAccount(tester);
    await openLogIn(tester);
    fakeServer.answers[_logInPath] = codeNeededAnswer;
    await submit(tester);
    expect(find.byType(LoginCodeScreen), findsOneWidget);
  }

  testWidgets('a login asks for the code, with the cookie of its first step', (
    tester,
  ) async {
    await reachCode(tester);
    // No "trust this phone" choice (user choice).
    expect(
      find.textContaining(RegExp('trust', caseSensitive: false)),
      findsNothing,
    );
    fakeServer.answers[_codePath] = refusal('INVALID_CODE', 401);
    await type(tester, codeField, '000000');
    expect(find.text(AuthFailure.wrongAppCode.message), findsOneWidget);

    fakeServer.answers[_codePath] = loggedInAnswer;
    await type(tester, codeField, '123456');
    expect(find.byType(LoginCodeScreen), findsNothing);
    expect(find.byType(LogInScreen), findsNothing);
    expect(find.text('Account'), findsOneWidget);
    final request = fakeServer.requests.last;
    expect(request.headers['cookie'], twoStepCookie);
    expect(request.headers['origin'], 'https://api-nudge.harrsh.com');
  });

  testWidgets('a backup code logs in too', (tester) async {
    await reachCode(tester);
    await tapAndSettle(tester, find.text('Use a backup code'));
    await submit(tester);
    expect(find.text('Enter a backup code.'), findsOneWidget);
    fakeServer.answers[_backupPath] = refusal('INVALID_BACKUP_CODE', 401);
    await type(tester, field('Backup code'), ' ${_codes.first} ');
    await submit(tester);
    expect(find.text(AuthFailure.wrongBackupCode.message), findsOneWidget);
    await tapAndSettle(tester, find.text('Use the app code'));
    expect(find.text(AuthFailure.wrongBackupCode.message), findsNothing);

    await tapAndSettle(tester, find.text('Use a backup code'));
    fakeServer.answers[_backupPath] = loggedInAnswer;
    await submit(tester);
    expect(find.byType(LoginCodeScreen), findsNothing);
    expect(fakeServer.log.last, '$_backupPath {"code":"${_codes.first}"}');
  });

  testWidgets('a code page with no cookie is a problem of the server', (
    tester,
  ) async {
    await pumpAccount(tester);
    await openLogIn(tester);
    fakeServer.answers[_logInPath] = Response(
      '{"twoFactorRedirect":true}',
      200,
    );
    await submit(tester);
    expect(find.text(AuthFailure.server.message), findsOneWidget);
    expect(find.byType(LoginCodeScreen), findsNothing);
  });

  testWidgets('closing the question about the data leads back', (tester) async {
    fakePhone.plan = null;
    await reachCode(tester);
    await addHabit(tester);
    fakeServer.answers[_codePath] = loggedInAnswer;
    // The button turns until the question is answered, so the page never settles.
    await tester.enterText(codeField, '123456');
    await pumpFrames(tester);
    expect(find.byType(DialogFrame), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LoginCodeScreen), findsNothing);
    expect(find.byType(LogInScreen), findsOneWidget);
  });

  for (final size in [const Size(360, 640), sidewaysPhone]) {
    testWidgets('the two-step pages fit large text on $size', (tester) async {
      final container = await pumpAccount(tester, isLoggedIn: true);
      fakeServer.answers[_sessionPath] = _sessionAnswer(isOn: false);
      useLargeText(tester, size: size);
      final router = container.read(routerProvider);
      // A page that does not fit fails the test by itself.
      for (final (route, extra) in [
        (AppRoute.twoStep, null),
        (
          AppRoute.authenticator,
          (
            uri: Uri.parse('otpauth://totp/Nudge?secret=$_key'),
            backupCodes: _codes,
          ),
        ),
        (AppRoute.backupCodes, _codes),
        (AppRoute.savedCodes, null),
        (AppRoute.loginCode, twoStepCookie),
      ]) {
        router.goNamed(route.name, extra: extra);
        await tester.pumpAndSettle();
      }
      expect(find.byType(LoginCodeScreen), findsOneWidget);
    });
  }
}
