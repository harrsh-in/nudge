import 'package:http/http.dart';
import 'package:nudge/core/account/play_integrity.dart';

// Why the server refused a request, by the code it sends, with the text for the user.
enum AuthFailure implements Exception {
  emailTaken('This email already has an account.', code: 'USER_ALREADY_EXISTS'),
  emailInvalid('Check your email address.', code: 'INVALID_EMAIL'),
  emailNotVerified('Verify your email first.', code: 'EMAIL_NOT_VERIFIED'),
  // No code: the server accepts the request, but gives no login.
  alreadyVerified('Your email is already verified. Go back and log in.'),
  wrongLogin('Wrong email or password.', code: 'INVALID_EMAIL_OR_PASSWORD'),
  wrongPassword('Wrong password.', code: 'INVALID_PASSWORD'),
  weakPassword('Use a stronger password.', code: 'WEAK_PASSWORD'),
  leakedPassword(
    'This password was found in a data leak. Choose another one.',
    code: 'PASSWORD_COMPROMISED',
  ),
  wrongCode(
    'This code is wrong or too old. Check it, or send a new one.',
    code: 'INVALID_OTP',
  ),
  expiredCode('This code is too old. Send a new one.', code: 'OTP_EXPIRED'),
  tooManyCodes(
    'Too many wrong codes. Send a new one.',
    code: 'TOO_MANY_ATTEMPTS',
  ),
  // These have a 401 or a 429 too, so they stay above the answers with no code of their own. Else a wrong code would log the user out.
  wrongAppCode(
    'This code is wrong. Enter the newest code of your authenticator app.',
    code: 'INVALID_CODE',
  ),
  wrongBackupCode(
    'This backup code is wrong or already used.',
    code: 'INVALID_BACKUP_CODE',
  ),
  twoStepLocked(
    'Too many wrong codes. Wait 15 minutes, then try again.',
    code: 'ACCOUNT_TEMPORARILY_LOCKED',
  ),
  loginTooSlow(
    'This login took too long. Go back and log in again.',
    code: 'INVALID_TWO_FACTOR_COOKIE',
  ),
  tooManyAppCodes(
    'Too many wrong codes. Go back and log in again.',
    code: 'TOO_MANY_ATTEMPTS_REQUEST_NEW_CODE',
  ),
  // Of a passkey. The first four also come from the phone (android/.../Passkeys.kt), by their names.
  noPasskey('This phone has no passkey for Nudge.'),
  passkeyExists('This phone has a passkey for this account already.'),
  passkeyNotAdded(
    'The passkey was not added. Try again.',
    code: 'FAILED_TO_VERIFY_REGISTRATION',
  ),
  passkeyFailed(
    'The passkey did not work. Try again.',
    code: 'AUTHENTICATION_FAILED',
  ),
  passkeyUnknown(
    'This passkey was deleted. Log in with your password.',
    code: 'PASSKEY_NOT_FOUND',
  ),
  passkeyTooSlow(
    'The passkey took too long. Try again.',
    code: 'CHALLENGE_NOT_FOUND',
  ),
  otherAccount('That passkey is of another account.'),
  loginTooOld('Log in again to add a passkey.', code: 'SESSION_NOT_FRESH'),
  blocked('This account is blocked.', code: 'USER_BLOCKED'),
  proRequired('Nudge Pro is needed to sync.', code: 'PRO_REQUIRED'),
  updateRequired('Update Nudge to go on.', code: 'FORCE_UPDATE_REQUIRED'),
  purchaseNotFound(
    'Google Play does not know this purchase.',
    code: 'PURCHASE_NOT_FOUND',
  ),
  purchaseTaken(
    'This purchase belongs to another account. Log in to that one.',
    code: 'PURCHASE_TAKEN',
  ),
  untrustedApp(
    'This app could not be verified. Install Nudge from Google Play.',
    code: 'INTEGRITY_FAILED',
    fix: PlayFix.getIntegrity,
  ),
  uncheckedApp(
    'Google Play could not check this app. Try again later.',
    code: 'INTEGRITY_UNAVAILABLE',
  ),
  playProtect(
    'Turn on Play Protect, scan your apps, remove harmful ones, then try again.',
    code: 'PLAY_PROTECT',
    fix: PlayFix.getStrongIntegrity,
  ),
  screenApp(
    'An app can see or control your screen. Close it and try again.',
    code: 'RISKY_APP',
    fix: PlayFix.closeScreenApps,
  ),
  // Google has no screen for this one.
  overlayApp(
    'An app can draw over the screen. Turn off its "Display over other apps" access and try again.',
    code: 'OVERLAY_APP',
  ),
  oldSecurityUpdate(
    'Install the latest security update of your phone to do this.',
    code: 'OLD_SECURITY_UPDATE',
    fix: PlayFix.getStrongIntegrity,
  ),
  // Above the plain 429, which would else win.
  tooManyChecks('Too many tries. Try again later.', code: 'TOO_MANY_CHECKS'),
  tooManyTries('Too many tries. Wait a minute, then try again.', status: 429),
  loggedOut('You were logged out. Log in and try again.', status: 401),
  offline('Could not reach the server. Check your internet and try again.'),
  server('The server has a problem. Try again later.');

  const AuthFailure(this.message, {this.code, this.status, this.fix});

  // Looks for the code in the text, as a proxy in front of the server can answer with a page in place of JSON.
  factory AuthFailure.of(Response response) => values.firstWhere(
    (failure) =>
        failure.status == response.statusCode ||
        (failure.code != null && response.body.contains('"${failure.code}"')),
    orElse: () => server,
  );

  final String message;
  final String? code;
  // For an answer without a code of its own. After the codes in the list, as a wrong login is a 401 too.
  final int? status;
  // What Google Play can show, so the user can fix it.
  final PlayFix? fix;
}
