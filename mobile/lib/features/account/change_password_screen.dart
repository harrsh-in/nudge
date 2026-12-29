import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/checked_request.dart';
import 'package:nudge/features/account/close_with_password_changed.dart';
import 'package:nudge/features/account/password_field.dart';
import 'package:nudge/features/account/submit_button.dart';

// The server refuses a new password without the current one.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen(this.account, {super.key});

  final Account account;

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen>
    with
        AccountRequest<ChangePasswordScreen>,
        CheckedRequest<ChangePasswordScreen>,
        CloseWithPasswordChanged<ChangePasswordScreen> {
  late final _current = newController();
  late final _password = newController();
  late final _confirmed = newController();

  Future<void> _change({bool acceptsLeak = false}) {
    final notifier = ref.read(accountProvider.notifier);
    return send((api) async {
      await notifier.renew(
        api.changePassword(
          widget.account,
          current: _current.text,
          password: _password.text,
          acceptsLeak: acceptsLeak,
        ),
      );
      savePassword();
      logEvent(UsageEvent.passwordChanged);
      closeWithPasswordChanged();
    }, onLeakAccepted: () => _change(acceptsLeak: true));
  }

  List<String?> get _problems => [
    passwordProblem(_current.text),
    passwordProblem(_password.text),
    repeatProblem(_confirmed.text, first: _password.text),
  ];

  void _submit() => submit(_problems, _change);

  @override
  Widget build(BuildContext context) {
    final [currentIssue, passwordIssue, confirmedIssue] = shown(_problems);
    return AccountPage(
      title: 'Change password',
      note: 'Your passkey is removed, so you add a new one after.',
      isSending: isSending,
      children: [
        PasswordField(
          controller: _current,
          onChanged: (_) => edited(),
          problem: currentIssue,
          label: 'Current password',
        ),
        PasswordField(
          controller: _password,
          onChanged: (_) => edited(),
          problem: passwordIssue,
          label: 'New password',
          isNew: true,
          showsRules: true,
        ),
        PasswordField(
          controller: _confirmed,
          onChanged: (_) => edited(),
          problem: confirmedIssue,
          label: 'Confirm new password',
          isNew: true,
          onSubmitted: _submit,
        ),
        SubmitButton(
          label: 'Change password',
          onTap: _submit,
          state: sendState,
        ),
      ],
    );
  }
}
