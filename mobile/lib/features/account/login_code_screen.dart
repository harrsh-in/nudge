import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widgets/quiet_button.dart';
import 'package:nudge/features/account/account_field.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/checked_request.dart';
import 'package:nudge/features/account/code_field.dart';
import 'package:nudge/features/account/start_login.dart';
import 'package:nudge/features/account/submit_button.dart';

// The second step of a login with two-step verification: a code of the authenticator app, or a backup code.
class LoginCodeScreen extends ConsumerStatefulWidget {
  const LoginCodeScreen(this.challenge, {super.key});

  final String challenge;

  @override
  ConsumerState<LoginCodeScreen> createState() => _LoginCodeScreenState();
}

class _LoginCodeScreenState extends ConsumerState<LoginCodeScreen>
    with AccountRequest<LoginCodeScreen>, CheckedRequest<LoginCodeScreen> {
  late final _code = newController();
  late final _backupCode = newController();
  var _isBackupCode = false;

  String get _typedCode => _isBackupCode ? _backupCode.text.trim() : _code.text;

  // Held, so a sync of the old login waits until the new one is saved.
  Future<void> _logIn() => sendChecked(
    (api) => ref.read(accountProvider.notifier).hold(() => _sendCode(api)),
  );

  Future<void> _sendCode(AuthApi api) async {
    final account = await api.sendLoginCode(
      challenge: widget.challenge,
      code: _typedCode,
      isBackupCode: _isBackupCode,
    );
    if (!mounted) return;
    // The login is used up, so a closed question leads back.
    final end = await startLogin(context, ref, account);
    if (end == LoginEnd.closed) return close();
    logEvent(UsageEvent.loggedIn, {'is_backup_code': _isBackupCode});
    closeAfterLogin(end);
  }

  // Read when it is sent: the last digit of a code sends it before the page is built again.
  String? get _problem =>
      _isBackupCode ? backupCodeProblem(_typedCode) : codeProblem(_typedCode);

  void _submit() => submit([_problem], _logIn);

  void _switchCode() => setState(() {
    _isBackupCode = !_isBackupCode;
    error = null;
  });

  @override
  Widget build(BuildContext context) {
    final issue = shown([_problem]).single;
    return AccountPage(
      title: 'Enter your code',
      note: _isBackupCode
          ? 'Enter one of your backup codes. Each one works once.'
          : 'Enter the $codeLength-digit code of your authenticator app.',
      isSending: isSending,
      children: [
        if (_isBackupCode)
          AccountField.backupCode(
            controller: _backupCode,
            onChanged: (_) => edited(),
            problem: issue,
            onSubmitted: _submit,
          )
        else
          CodeField(
            controller: _code,
            onChanged: (_) => edited(),
            onFilled: _submit,
            problem: issue,
          ),
        SubmitButton(label: 'Log in', onTap: _submit, state: sendState),
        QuietButton(
          _isBackupCode ? 'Use the app code' : 'Use a backup code',
          onPressed: _switchCode,
        ),
      ],
    );
  }
}
