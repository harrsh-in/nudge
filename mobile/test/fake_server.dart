import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/app_update/update_checks.dart';

import 'fake_phone.dart';
import 'fake_sync.dart';

const testName = 'Asha';
const testEmail = 'asha@example.com';
const testPassword = 'First-password-1';
const testToken = 'signed.token';
const testBearer = 'Bearer $testToken';

final testAccount = Account.fromJson(const {
  'id': 'user-1',
  'name': testName,
  'email': testEmail,
  'token': testToken,
});

// The answer to a login or a verified email.
final loggedInAnswer = Response(
  jsonEncode({
    'user': {'id': testAccount.userId, 'name': testName, 'email': testEmail},
  }),
  200,
  headers: {'set-auth-token': testToken},
);

// The cookie of a login that waits for its two-step code, and the answer that sets it. The first cookie drops the login that Better Auth made.
const twoStepCookie = '__Secure-better-auth.two_factor=pending.signature';
final codeNeededAnswer = Response(
  '{"twoFactorRedirect":true,"twoFactorMethods":["totp"]}',
  200,
  headers: {
    'set-cookie':
        '__Secure-better-auth.session_token=; Max-Age=0; Path=/,$twoStepCookie; Max-Age=600; Path=/; HttpOnly',
  },
);

Response refusal(String code, [int status = 400]) =>
    Response(jsonEncode({'code': code}), status);

Response blockedAnswer() => Response(
  jsonEncode({'code': 'USER_BLOCKED', 'userId': testAccount.userId}),
  403,
);

const planPath = '/purchases/entitlement';

// What the server says the account has bought.
Response planAnswer(Map<String, Object?>? plan) =>
    Response(jsonEncode({'entitlement': plan}), 200);

// Stands in for the API.
class FakeServer {
  final requests = <Request>[];
  // The reads of the plan, apart from the rest, as the app makes them on its own.
  final planReads = <Request>[];
  // The same for the reads of the two-step state, which the account page makes on its own.
  final sessionReads = <Request>[];
  // The same for the questions about the oldest version allowed.
  final versionReads = <Request>[];
  // The answer of each path, without `/api/auth`. Any other path works and says nothing. The account has Pro unless a test says otherwise.
  final answers = <String, Response>{planPath: planAnswer(lifetimePro)};
  final sync = FakeSync();
  // Runs once, before the next push is answered.
  Future<void> Function()? beforePush;
  // Holds every answer back until it is done.
  Future<void> delay = Future.value();
  bool isReachable = true;
  // Whether the new password is a leaked one, which the user has to accept.
  bool refusesLeaked = false;
  // The paths, without `/api/auth`, where the server cannot take the proof of Google Play alone and asks for the security check.
  final checkedPaths = <String>{};

  late final client = MockClient((request) async {
    switch (request.url.path) {
      case planPath:
        planReads.add(request);
      case '/api/auth/get-session':
        sessionReads.add(request);
      case appConfigPath:
        versionReads.add(request);
      default:
        requests.add(request);
    }
    await delay;
    if (!isReachable) throw ClientException('No route to host');
    if (request.url.path == '/sync/push') {
      final run = beforePush;
      beforePush = null;
      await run?.call();
    }
    if (checkedPaths.contains(_pathOf(request)) &&
        !request.headers.containsKey('x-captcha-response')) {
      return refusal('MISSING_RESPONSE');
    }
    if (refusesLeaked && !_acceptsLeak(request)) {
      return refusal('PASSWORD_COMPROMISED');
    }
    return answers[_pathOf(request)] ??
        (request.url.path.startsWith('/sync/')
            ? sync.answer(request)
            : Response('{}', 200));
  });

  // Path and body of each request.
  List<String> get log => [
    for (final request in requests) '${_pathOf(request)} ${request.body}',
  ];

  bool _acceptsLeak(Request request) =>
      request.headers['x-accept-leaked-password'] == 'true';

  String _pathOf(Request request) =>
      request.url.path.replaceFirst('/api/auth', '');
}
