import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widgets/confirm_dialog.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/backup_code_grid.dart';
import 'package:nudge/features/account/checked_request.dart';
import 'package:nudge/features/account/password_field.dart';
import 'package:nudge/features/account/submit_button.dart';

// The backup codes that are not used yet, and new ones in their place. Both need the password (user choice).
class SavedCodesScreen extends ConsumerStatefulWidget {
  const SavedCodesScreen(this.account, {super.key});

  final Account account;

  @override
  ConsumerState<SavedCodesScreen> createState() => _SavedCodesScreenState();
}

class _SavedCodesScreenState extends ConsumerState<SavedCodesScreen>
    with AccountRequest<SavedCodesScreen>, CheckedRequest<SavedCodesScreen> {
  late final _password = newController();
  // Null until the password has opened them.
  List<String>? _codes;

  Future<void> _show() => send((api) async {
    final codes = await api.backupCodes(
      widget.account,
      password: _password.text,
    );
    if (mounted) setState(() => _codes = codes);
  });

  Future<void> _makeNew() async {
    final isConfirmed = await showConfirmDialog(
      context,
      title: 'Make new codes?',
      message: 'The old codes stop working.',
      confirmLabel: 'Make new',
    );
    if (!isConfirmed || !mounted) return;
    await send((api) async {
      final codes = await api.newBackupCodes(
        widget.account,
        password: _password.text,
      );
      logEvent(UsageEvent.backupCodesReplaced);
      if (mounted) setState(() => _codes = codes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final codes = _codes;
    final problem = passwordProblem(_password.text);
    void submitPassword() => submit([problem], _show);
    return AccountPage(
      title: 'Backup codes',
      note: switch (codes) {
        null => 'Enter your password to see the codes you have not used.',
        [] => 'No codes left.',
        _ => 'If you lose your authenticator app, each code logs you in once.',
      },
      isSending: isSending,
      children: [
        if (codes == null) ...[
          PasswordField(
            controller: _password,
            onChanged: (_) => edited(),
            problem: shown([problem]).single,
            onSubmitted: submitPassword,
          ),
          SubmitButton(
            label: 'Show codes',
            onTap: submitPassword,
            state: sendState,
          ),
        ] else ...[
          if (codes.isNotEmpty) ...[
            BackupCodeGrid(codes),
            const SizedBox(height: space12),
          ],
          SubmitButton(
            label: 'Make new codes',
            onTap: _makeNew,
            state: sendState,
          ),
        ],
      ],
    );
  }
}
