import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/account/passkeys.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widgets/quiet_button.dart';
import 'package:nudge/features/account/account_field.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/checked_request.dart';
import 'package:nudge/features/account/page_switch.dart';
import 'package:nudge/features/account/password_field.dart';
import 'package:nudge/features/account/start_login.dart';
import 'package:nudge/features/account/submit_button.dart';

class LogInScreen extends ConsumerStatefulWidget {
  const LogInScreen({super.key});

  @override
  ConsumerState<LogInScreen> createState() => _LogInScreenState();
}

class _LogInScreenState extends ConsumerState<LogInScreen>
    with AccountRequest<LogInScreen>, CheckedRequest<LogInScreen> {
  late final _email = newController();
  late final _password = newController();
  // Set when the logged-in user logs in again, for what needs a new login. Read once, as the login changes it.
  late final _current = ref.read(accountProvider).value;

  String get _typedEmail => _current?.email ?? _email.text.trim();

  Future<void> _finish(Account account, {bool isPasskey = false}) async {
    if (!mounted) return;
    final end = await startLogin(context, ref, account);
    if (end == LoginEnd.closed) return;
    logEvent(UsageEvent.loggedIn, {'is_passkey': isPasskey});
    closeAfterLogin(end);
  }

  // A login ends the one before on the server, so a sync of the old one waits until the new one is saved.
  Future<void> _holding(Future<void> Function() login) =>
      ref.read(accountProvider.notifier).hold(login);

  Future<void> _logInWithPasskey() => sendChecked(
    (api) => _holding(() => _usePasskey(api)),
    savesPassword: false,
  );

  Future<void> _usePasskey(AuthApi api) async {
    final passkeys = ref.read(passkeysProvider);
    final (:options, :challenge) = await api.startPasskeyLogin(
      account: _current,
    );
    final answer = await passkeys.get(options);
    if (answer == null) return;
    final Account account;
    try {
      account = await api.logInWithPasskey(
        challenge: challenge,
        answer: answer,
      );
    } on AuthFailure catch (failure) {
      // Deleted in Nudge, but still offered by the password manager.
      if (failure == AuthFailure.passkeyUnknown) {
        if (jsonDecode(answer) case {'id': final String credentialId}) {
          await passkeys.forget(credentialId);
        }
      }
      rethrow;
    }
    await _finish(account, isPasskey: true);
  }

  Future<void> _logIn() =>
      sendChecked((api) => _holding(() => _usePassword(api)));

  Future<void> _usePassword(AuthApi api) async {
    final PasswordLogin login;
    try {
      login = await api.logIn(email: _typedEmail, password: _password.text);
    } on AuthFailure catch (failure) {
      if (failure != AuthFailure.emailNotVerified) rethrow;
      // The server has sent a new code by now.
      return openVerifyEmail(_typedEmail);
    }
    if (login.challenge case final challenge?) {
      return openPage(AppRoute.loginCode, extra: challenge);
    }
    if (login.account case final account?) await _finish(account);
  }

  List<String?> get _problems => [
    emailProblem(_typedEmail),
    passwordProblem(_password.text),
  ];

  void _submit() => submit(_problems, _logIn);

  @override
  Widget build(BuildContext context) {
    final [emailIssue, passwordIssue] = shown(_problems);
    final current = _current;
    final canUsePasskeys = ref.watch(canUsePasskeysProvider).value ?? false;
    return AccountPage(
      title: current == null ? 'Log in' : 'Log in again',
      note: current == null
          ? 'Enter your email and password. This logs out your other phone: open Nudge on it first, or changes it has not sent are lost.'
          : 'Adding a passkey needs a new login as ${current.email}.',
      isSending: isSending,
      // Sign up opens only from the paywall (user choice).
      footer: current == null
          ? PageSwitch(
              question: 'No account yet?',
              label: 'Sign up',
              onTap: openPaywall,
            )
          : null,
      children: [
        if (current == null)
          AccountField.email(
            controller: _email,
            onChanged: (_) => edited(),
            problem: emailIssue,
          ),
        PasswordField(
          controller: _password,
          onChanged: (_) => edited(),
          problem: passwordIssue,
          onSubmitted: _submit,
        ),
        SubmitButton(label: 'Log in', onTap: _submit, state: sendState),
        if (canUsePasskeys)
          QuietButton('Log in with passkey', onPressed: _logInWithPasskey),
        if (current == null)
          QuietButton(
            'Forgot your password?',
            onPressed: () => context.pushNamed(
              AppRoute.forgotPassword.name,
              extra: _typedEmail,
            ),
          ),
      ],
    );
  }
}
