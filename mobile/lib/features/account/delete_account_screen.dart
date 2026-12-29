import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/app_icons.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/pro/pro_provider.dart';
import 'package:nudge/core/save_or_tell.dart';
import 'package:nudge/core/sync/phone_data.dart';
import 'package:nudge/core/tell.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widgets/field_row.dart';
import 'package:nudge/core/widgets/section_header.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/checked_request.dart';
import 'package:nudge/features/account/password_field.dart';
import 'package:nudge/features/account/submit_button.dart';

const _erased = [
  (icon: nameIcon, label: 'Name and email'),
  (
    icon: Icons.devices_outlined,
    label: 'Password, passkeys, two-step and all logins',
  ),
  (
    icon: Icons.cloud_outlined,
    label: 'The copy of your habits, tasks and notes',
  ),
];

// Says what is erased and what stays, and asks for the password.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen(this.account, {super.key});

  final Account account;

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen>
    with
        AccountRequest<DeleteAccountScreen>,
        CheckedRequest<DeleteAccountScreen> {
  late final _password = newController();

  Future<void> _delete() {
    final notifier = ref.read(accountProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final database = ref.read(databaseProvider);
    return send((api) async {
      await api.deleteAccount(widget.account, password: _password.text);
      logEvent(UsageEvent.accountDeleted);
      // Before the account is gone from the phone, as its pages are empty without it.
      closeToStart();
      if (await saveOrTell(messenger, () async {
        await notifier.leave();
        await forgetOwner(database);
      })) {
        tell(messenger, 'Account erased from our server');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final problem = passwordProblem(_password.text);
    void submitPassword() => submit([problem], _delete);
    return AccountPage(
      title: 'Delete account',
      note: 'Your account is removed for good, not just hidden. Nobody can bring it back.',
      isSending: isSending,
      children: [
        const SectionHeader('ERASED FROM OUR SERVER'),
        for (final (:icon, :label) in _erased)
          FieldRow(
            label: label,
            icon: icon,
            inset: 0,
            trailing: const SizedBox.shrink(),
          ),
        const SizedBox(height: space24),
        const SectionHeader('STAYS ON THIS PHONE'),
        const FieldRow(
          label: 'Your habits and tasks',
          icon: Icons.smartphone,
          inset: 0,
          trailing: SizedBox.shrink(),
        ),
        if (ref.watch(entitlementProvider).value?.isRenewing ?? false) ...[
          const SizedBox(height: space12),
          const Text(
            'This also stops your subscription. It will not renew, and nothing is refunded.',
            style: rowStyle,
          ),
        ],
        const SizedBox(height: space24),
        PasswordField(
          controller: _password,
          onChanged: (_) => edited(),
          problem: shown([problem]).single,
          onSubmitted: submitPassword,
        ),
        SubmitButton(
          label: 'Delete account',
          onTap: submitPassword,
          state: sendState,
          isDelete: true,
        ),
      ],
    );
  }
}
