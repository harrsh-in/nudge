import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/api_client.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/account/play_integrity.dart';
import 'package:nudge/core/account/send_request.dart';

const _tokenHeader = 'set-auth-token';
// The ends of the names of the cookies that carry a login to its two-step code, and a passkey to its challenge.
const _twoStepCookie = '.two_factor';
const _passkeyCookie = '.better-auth-passkey';

// A login with a password gives the account, or the cookie that goes with the two-step code.
typedef PasswordLogin = ({Account? account, String? challenge});

// What an authenticator app needs, and the codes that work without it.
typedef TwoStepSetup = ({Uri uri, List<String> backupCodes});

// What the phone makes or uses a passkey from, and the cookie that goes back with its answer.
typedef PasskeyRequest = ({String options, String challenge});

// [credentialId] is what the password manager knows it by.
typedef Passkey = ({
  String passkeyId,
  String credentialId,
  String name,
  DateTime createdAt,
});

final authApiProvider = Provider(
  (providerRef) => AuthApi(
    providerRef.watch(apiClientProvider),
    providerRef.watch(playIntegrityProvider),
  ),
);

// The account paths of the API. Each call throws an [AuthFailure] when it does not work. A path without a login carries a proof of Google Play (`needsProof`). When the server cannot take that alone, it fails with `checkNeeded`, and the call goes again with `check`, the token of the security check, which works once. With `acceptsLeak` the server takes a password that is known from a data leak.
class AuthApi {
  const AuthApi(this._client, this._integrity);

  final Client _client;
  final PlayIntegrity _integrity;

  // The server then sends a code to [email].
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
    String? check,
    bool acceptsLeak = false,
  }) => _post(
    '/sign-up/email',
    {'name': name, 'email': email, 'password': password},
    check: check,
    needsProof: true,
    acceptsLeak: acceptsLeak,
  );

  Future<PasswordLogin> logIn({
    required String email,
    required String password,
    String? check,
  }) async {
    final response = await _post(
      '/sign-in/email',
      {'email': email, 'password': password},
      check: check,
      needsProof: true,
    );
    return switch (jsonDecode(response.body)) {
      {'twoFactorRedirect': true} => (
        account: null,
        challenge: _cookie(response, _twoStepCookie),
      ),
      _ => (account: _account(response), challenge: null),
    };
  }

  // The second step of a login: the code of the authenticator app, or a backup code.
  Future<Account> sendLoginCode({
    required String challenge,
    required String code,
    required bool isBackupCode,
    String? check,
  }) async => _account(
    await _post(
      isBackupCode
          ? '/two-factor/verify-backup-code'
          : '/two-factor/verify-totp',
      {'code': code},
      challenge: challenge,
      check: check,
      needsProof: true,
    ),
  );

  Future<bool> isTwoStepOn(Account account) async {
    final response = await _get('/get-session', account: account);
    return switch (jsonDecode(response.body)) {
      {'user': {'twoFactorEnabled': final bool isOn}} => isOn,
      // An ended login answers with nothing.
      null => throw AuthFailure.loggedOut,
      _ => throw AuthFailure.server,
    };
  }

  // Two-step is on only once [turnOnTwoStep] has a right code.
  Future<TwoStepSetup> setUpTwoStep(
    Account account, {
    required String password,
  }) async {
    final response = await _post('/two-factor/enable', {
      'password': password,
    }, account: account);
    return switch (jsonDecode(response.body)) {
      {'totpURI': final String uri, 'backupCodes': final List<Object?> codes} =>
        (uri: Uri.parse(uri), backupCodes: codes.cast<String>()),
      _ => throw AuthFailure.server,
    };
  }

  // Returns the account with its new token.
  Future<Account> turnOnTwoStep(
    Account account, {
    required String code,
    String? check,
  }) async => _renewed(
    account,
    await _post(
      '/two-factor/verify-totp',
      {'code': code},
      account: account,
      check: check,
      needsProof: true,
    ),
  );

  // Returns the account with its new token.
  Future<Account> turnOffTwoStep(
    Account account, {
    required String password,
  }) async => _renewed(
    account,
    await _post('/two-factor/disable', {
      'password': password,
    }, account: account),
  );

  // The backup codes that are not used yet.
  Future<List<String>> backupCodes(
    Account account, {
    required String password,
  }) async => _backupCodes(
    await sendRequest(
      '/backup-codes',
      (url) => _client.post(
        url,
        headers: {...jsonHeader, ...account.headers},
        body: jsonEncode({'password': password}),
      ),
    ),
  );

  // The old ones stop working.
  Future<List<String>> newBackupCodes(
    Account account, {
    required String password,
  }) async => _backupCodes(
    await _post('/two-factor/generate-backup-codes', {
      'password': password,
    }, account: account),
  );

  // Logs in too.
  Future<Account> verifyEmail({
    required String email,
    required String code,
    String? check,
  }) async => _account(
    await _post(
      '/email-otp/verify-email',
      {'email': email, 'otp': code},
      check: check,
      needsProof: true,
    ),
  );

  Future<void> sendVerifyCode({required String email, String? check}) => _post(
    '/email-otp/send-verification-otp',
    {'email': email, 'type': 'email-verification'},
    check: check,
    needsProof: true,
  );

  Future<void> sendResetCode({required String email, String? check}) => _post(
    '/email-otp/request-password-reset',
    {'email': email},
    check: check,
    needsProof: true,
  );

  // Logs out every phone of the account.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
    String? check,
    bool acceptsLeak = false,
  }) => _post(
    '/email-otp/reset-password',
    {'email': email, 'otp': code, 'password': password},
    check: check,
    needsProof: true,
    acceptsLeak: acceptsLeak,
  );

  Future<void> logOut(Account account) =>
      _post('/sign-out', const {}, account: account);

  Future<void> changeName(Account account, String name) =>
      _post('/update-user', {'name': name}, account: account);

  // The server then sends a code to [newEmail].
  Future<void> sendNewEmailCode(
    Account account, {
    required String newEmail,
    String? check,
  }) => _post(
    '/email-otp/request-email-change',
    {'newEmail': newEmail},
    account: account,
    check: check,
    needsProof: true,
  );

  Future<void> changeEmail(
    Account account, {
    required String newEmail,
    required String code,
    String? check,
  }) => _post(
    '/email-otp/change-email',
    {'newEmail': newEmail, 'otp': code},
    account: account,
    check: check,
    needsProof: true,
  );

  // Logs out every other phone, and returns the account with its new token.
  Future<Account> changePassword(
    Account account, {
    required String current,
    required String password,
    bool acceptsLeak = false,
  }) async {
    final response = await _post(
      '/change-password',
      {
        'currentPassword': current,
        'newPassword': password,
        'revokeOtherSessions': true,
      },
      account: account,
      acceptsLeak: acceptsLeak,
    );
    return _renewed(account, response);
  }

  Future<PasskeyRequest> startAddingPasskey(Account account) async =>
      _passkeyRequest(
        await _get('/passkey/generate-register-options', account: account),
      );

  Future<void> addPasskey(
    Account account, {
    required String challenge,
    required String answer,
  }) => _post(
    '/passkey/verify-registration',
    {'response': jsonDecode(answer) as Object},
    account: account,
    challenge: challenge,
  );

  // With [account] the phone offers only its passkeys.
  Future<PasskeyRequest> startPasskeyLogin({
    String? check,
    Account? account,
  }) async => _passkeyRequest(
    await _get(
      '/passkey/generate-authenticate-options',
      account: account,
      check: check,
      needsProof: true,
    ),
  );

  // Needs no security check of its own, as the challenge came from a request that had one.
  Future<Account> logInWithPasskey({
    required String challenge,
    required String answer,
  }) async => _account(
    await _post(
      '/passkey/verify-authentication',
      {'response': jsonDecode(answer) as Object},
      challenge: challenge,
      needsProof: true,
    ),
  );

  Future<List<Passkey>> passkeys(Account account) async {
    final response = await _get(
      '/passkey/list-user-passkeys',
      account: account,
    );
    return switch (jsonDecode(response.body)) {
      final List<Object?> saved => [
        for (final passkey in saved)
          if (passkey case {
            'id': final String passkeyId,
            'credentialID': final String credentialId,
            'name': final String name,
            'createdAt': final String createdAt,
          })
            (
              passkeyId: passkeyId,
              credentialId: credentialId,
              name: name,
              createdAt: DateTime.parse(createdAt).toLocal(),
            ),
      ],
      _ => throw AuthFailure.server,
    };
  }

  Future<void> deletePasskey(Account account, String passkeyId) =>
      _post('/passkey/delete-passkey', {'id': passkeyId}, account: account);

  // The server erases the account and its logins for good.
  Future<void> deleteAccount(Account account, {required String password}) =>
      _post('/delete-user', {'password': password}, account: account);

  Future<Response> _get(
    String path, {
    Account? account,
    String? check,
    bool needsProof = false,
  }) => sendRequest(
    '/api/auth$path',
    (url) async => _client.get(
      url,
      headers: {
        'x-captcha-response': ?check,
        if (needsProof) 'x-integrity-token': ?await _proof(url, ''),
        ...?account?.headers,
      },
    ),
  );

  // A proof of Google Play for a request with [content].
  Future<String?> _proof(Uri url, String content) =>
      _integrity.token('${url.path}\n$content');

  // [challenge] is the cookie of a step that waits for its second request. The server takes a cookie only with the address of the API as its origin.
  Future<Response> _post(
    String path,
    Map<String, Object> body, {
    String? check,
    Account? account,
    String? challenge,
    bool acceptsLeak = false,
    bool needsProof = false,
  }) => sendRequest('/api/auth$path', (url) async {
    final content = jsonEncode(body);
    final proof = needsProof ? await _proof(url, content) : null;
    return _client.post(
      url,
      headers: {
        ...jsonHeader,
        'x-captcha-response': ?check,
        'x-integrity-token': ?proof,
        if (acceptsLeak) 'x-accept-leaked-password': 'true',
        if (challenge != null) ...{'cookie': challenge, 'origin': url.origin},
        ...?account?.headers,
      },
      body: content,
    );
  });

  // The `name=value` of the cookie that [response] sets, whose name ends with [name].
  String _cookie(Response response, String name) {
    for (final header
        in response.headersSplitValues['set-cookie'] ?? const <String>[]) {
      final pair = header.split(';').first;
      final [cookieName, ...value] = pair.split('=');
      if (cookieName.endsWith(name) && value.join().isNotEmpty) return pair;
    }
    throw AuthFailure.server;
  }

  List<String> _backupCodes(Response response) =>
      switch (jsonDecode(response.body)) {
        {'backupCodes': final List<Object?> codes} => codes.cast<String>(),
        _ => throw AuthFailure.server,
      };

  PasskeyRequest _passkeyRequest(Response response) =>
      (options: response.body, challenge: _cookie(response, _passkeyCookie));

  // Some changes end the old token and send a new one.
  Account _renewed(Account account, Response response) =>
      account.copyWith(token: response.headers[_tokenHeader]);

  Account _account(Response response) =>
      switch ((jsonDecode(response.body), response.headers[_tokenHeader])) {
        ({'user': final Map<String, Object?> user}, final token?) =>
          Account.fromJson({...user, 'token': token}),
        ({'token': null}, _) => throw AuthFailure.alreadyVerified,
        _ => throw AuthFailure.server,
      };
}
