# Accounts and login

- better-auth with email and password. The email must be verified before the first sign-in (user choice).
- A password has 8 to 128 characters with a small letter, a capital letter, a number and one of the symbols ! @ # $ % & * - _ . (common ones only, as a long list confuses). Other characters are allowed, but do not count as a symbol. The user wants these rules, although NIST SP 800-63B-4 and OWASP advise against them and ask for length (15 without a second factor) and a check for leaked passwords. The strength bar gives its top level only for 15 or more characters. One pattern for login, sign-up, reset and change, the same in the app and the API (user choice). A test of the app compares the two.
- A new password is checked against Have I Been Pwned on sign-up, reset and change, not on login. If it does not answer, 3 tries within 10 seconds, then the password is accepted with `accounts.is_password_checked` false. A leaked password is only a warning: the user can choose another one, which is the highlighted button, or use it anyway (header `x-accept-leaked-password`). That choice is not stored. The strength bar does not change for a leaked password: it shows only the rules and the length. No automatic check later for now (user choice).
- Verification and password reset use a 6-digit code typed in the app, not a link (user choice).
- Emails go out through Resend (user choice).
- Every auth path that works without a session, plus account delete and each change of password, email, passkey or two-step, needs a Play Integrity verdict that holds (user choice). Sync and purchases do not. No Turnstile and no other way in: while Google cannot be asked, these requests are refused (user choice, login uptime does not matter before there are users). `/live` and `/health` have no check, as an uptime service calls them.
- Better Auth paths that the app does not use are closed.
- Sign-up says when an email is already registered (user choice), so the user goes to login instead of waiting for a code. Password reset does not say whether an email is known.
- The app sends the signed token from the `set-auth-token` header as a bearer token. The only cookies it sends are the two of the next section, as a cookie without an `Origin` is refused.
- Sessions are in Postgres and Redis, so losing Redis signs nobody out. Codes and the rate limits of Better Auth are only in Redis. The other rate limits are counted in memory.
- Deleting an account is a hard delete, for the GDPR and Google Play (user choice): the rows of the user, password and sessions are erased, never soft deleted. The app, the sign-up page and the privacy policy must say so clearly. It asks for the password.
- A new email needs only a code sent to the new address. No code from the old one (user choice).
- Logging out always works on the phone, also offline, where it can lose changes that were not synced yet. The server is told if it can be reached.
- A logout erases all habits, tasks, results and categories from the phone, after a clear question, so the next login starts clean (user choice). It syncs first, and says so when some changes could not be sent.
- Only a login to an account with Pro asks what to do with data on the phone: add it to the account, or delete it from the phone. Without Pro nothing is asked, as nothing comes from the account, and the data is added when Pro starts (user choice). A new account is empty, so no question.
- When the server ends a login, the data synced with that account is erased from the phone, unsent changes included, so no other account gets it (user choice, it replaces keeping it). A new password set on this phone is no ended login: a request refused meanwhile waits for the new login, and nothing is erased (user choice). Data never sent stays, such as of an account deleted as unpaid. So a server reset or restore that ends logins erases synced data on phones.
- An account with no purchase of any status, no granted Pro and no block is deleted 48 hours after sign-up (user choice). Never while notifications are not set up, or while Pub/Sub or Google Play cannot be asked.
- Pro with no purchase (give, remove) and the verified reviewer account for Google Play are made from `scripts/manage.sh` (user choice).
- A delete is refused while Google Play cannot be asked to stop the subscription, so nobody is charged for a deleted account (user choice). A delete by email is done from `scripts/manage.sh` (user choice).
- Blocking a user (user choice): done from `scripts/manage.sh`. The server refuses the user at once, and the app erases the data of that account from the phone at its next contact with the server, unsent changes included. An offline phone keeps its data until then. The data on the server stays.
- Sessions stay one rolling token, with no separate refresh token (user choice).
- Play Integrity (user choice): not checked on each request of a logged-in user. It is always on for the real server, with no switch to turn it off, and off with the API on this computer, so a build put on a phone by cable logs in only there. The Google Cloud project is linked. All responses in Play Console are on, and the server enforces recent device activity, Play Protect and app access risk (user choice). The user wants it strict, even when real users are locked out: Play Protect off is refused, so are outside apps that see, control or cover the screen, and a new password or email and account delete need strong integrity on Android 13 and newer. Account delete is not exempt. Google's own fix screen is shown where it has one. Each proof works once, and one IP gets 200 checks a day, as Google's daily quota is shared by all users.
- One phone per account (user choice): a new login ends all older ones. The old phone then loses its unsent changes, and the Log in page warns of it (user choice).

## Passkeys and two-step verification (version 3.0.0)

- Every account has a password. A passkey is added only while logged in (user choice). So a lost passkey means a login with the password.
- A passkey login asks for no TOTP code (user choice). One passkey per account: a new one deletes the old (user choice). A password change or reset deletes it, as a thief may have added it, and the app asks for a new one and recommends two-step again (user choice). Two-step stays on.
- A lost authenticator and all backup codes: the user writes to the contact email, and two-step is turned off from `scripts/manage.sh` (user choice).
- No "trust this phone" choice on the two-step screen (user choice), and the server does not trust a device either.
- The unused backup codes can be seen again and made new, on their own page of Account, for the password (user choice).
- A passkey added again replaces the old one in the password manager: the server gives the account id as the WebAuthn user id, and the email as its name (user choice).
- Adding a passkey needs a login younger than 1 day. The app then asks to log in again in place, so no data is erased.
- The pending two-step login and the passkey challenge are signed cookies. The app sends them back on the next request only, with `Origin` set to the API address. It sends no other cookie.
- Deleting an account needs the password also on the server, as Better Auth alone accepts a login younger than 1 day without it.
