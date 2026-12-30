import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/account/play_integrity.dart';
import 'package:nudge/core/pro/purchase_api.dart';

import 'fake_server.dart';

const _channel = MethodChannel('nudge/integrity');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  late FakeServer server;

  setUp(() {
    calls.clear();
    server = FakeServer()
      ..answers['/sign-in/email'] = loggedInAnswer
      ..answers['/purchases'] = planAnswer(null)
      ..answers['/backup-codes'] = Response('{"backupCodes":[]}', 200);
  });
  tearDown(
    () =>
        binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null),
  );

  void answer(String? Function() token) => binding.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return token();
      });

  Future<String?> sentProof({int cloudProject = 7}) async {
    await AuthApi(
      server.client,
      PlayIntegrity(cloudProject),
    ).logIn(email: testEmail, password: testPassword);
    return server.requests.single.headers['x-integrity-token'];
  }

  test('a login sends a proof for its method, path and body', () async {
    answer(() => 'proof');
    expect(await sentProof(), 'proof');
    final content =
        'POST\n/api/auth/sign-in/email\n${server.requests.single.body}';
    expect(calls.single.arguments, {
      'cloudProject': 7,
      'requestHash': '${sha256.convert(content.codeUnits)}',
    });
  });

  test('with no Google Cloud project nothing is asked', () async {
    answer(() => 'proof');
    expect(await sentProof(cloudProject: 0), isNull);
    expect(calls, isEmpty);
  });

  test('a login goes on when Google Play gives no proof', () async {
    answer(() => throw PlatformException(code: '-3'));
    expect(await sentProof(), isNull);
  });

  test('the proof of a logged-in request is made for its login too', () async {
    answer(() => 'proof');
    await PurchaseApi(
      server.client,
      const PlayIntegrity(7),
    ).report(testAccount, productId: 'pro', purchaseToken: 'token');
    final content =
        'POST\n/purchases\n${server.requests.single.body}\n$testBearer';
    expect(calls.single.arguments, {
      'cloudProject': 7,
      'requestHash': '${sha256.convert(content.codeUnits)}',
    });
    expect(server.requests.single.headers['x-integrity-token'], 'proof');
  });

  test('what changes or shows an account sends a proof', () async {
    answer(() => 'proof');
    final newToken = Response('{}', 200, headers: {'set-auth-token': 'new'});
    final codes = Response('{"backupCodes":[]}', 200);
    server.answers.addAll({
      '/two-factor/enable': Response(
        '{"totpURI":"otpauth://totp/Nudge","backupCodes":[]}',
        200,
      ),
      '/two-factor/verify-totp': newToken,
      '/two-factor/disable': newToken,
      '/two-factor/generate-backup-codes': codes,
      '/change-password': newToken,
      '/email-otp/verify-email': loggedInAnswer,
    });
    final api = AuthApi(server.client, const PlayIntegrity(7));
    for (final request in <Future<void> Function()>[
      () => api.changePassword(
        testAccount,
        current: testPassword,
        password: testPassword,
      ),
      () => api.deleteAccount(testAccount, password: testPassword),
      () => api.addPasskey(testAccount, challenge: 'cookie', answer: '{}'),
      () => api.deletePasskey(testAccount, 'saved-1'),
      () => api.backupCodes(testAccount, password: testPassword),
      () => api.newBackupCodes(testAccount, password: testPassword),
      () => api.setUpTwoStep(testAccount, password: testPassword),
      () => api.turnOnTwoStep(testAccount, code: '123456'),
      () => api.turnOffTwoStep(testAccount, password: testPassword),
      () => api.sendNewEmailCode(testAccount, newEmail: testEmail),
      () => api.changeEmail(testAccount, newEmail: testEmail, code: '123456'),
      // And what works without a login.
      () => api.verifyEmail(email: testEmail, code: '123456'),
      () => api.sendVerifyCode(email: testEmail),
      () => api.sendResetCode(email: testEmail),
      () => api.resetPassword(
        email: testEmail,
        code: '123456',
        password: testPassword,
      ),
    ]) {
      server.requests.clear();
      await request();
      expect(
        server.requests.single.headers['x-integrity-token'],
        'proof',
        reason: server.requests.single.url.path,
      );
    }
  });

  test('only a refused app opens the screen of Google', () async {
    answer(() => null);
    await const PlayIntegrity(7).showFix(AuthFailure.uncheckedApp);
    await const PlayIntegrity(7).showFix(AuthFailure.untrustedApp);
    expect(calls.single.method, 'fix');
    expect(calls.single.arguments, {'cloudProject': 7});
  });

  test('another request of a logged-in user needs no proof', () async {
    answer(() => 'proof');
    await AuthApi(server.client, const PlayIntegrity(7)).logOut(testAccount);
    expect(calls, isEmpty);
  });
}
