import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/account/passkeys.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widgets/confirm_dialog.dart';
import 'package:nudge/core/widgets/field_row.dart';
import 'package:nudge/core/widgets/hint_text.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/load_retry.dart';
import 'package:nudge/features/account/passkey_list_provider.dart';
import 'package:nudge/features/account/submit_button.dart';

// The passkeys of the account, each with the day it was added.
class PasskeysScreen extends ConsumerStatefulWidget {
  const PasskeysScreen(this.account, {super.key});

  final Account account;

  @override
  ConsumerState<PasskeysScreen> createState() => _PasskeysScreenState();
}

class _PasskeysScreenState extends ConsumerState<PasskeysScreen>
    with AccountRequest<PasskeysScreen> {
  void _reload() => ref.invalidate(passkeyListProvider(widget.account));

  Future<void> _add() => send((api) async {
    final passkeys = ref.read(passkeysProvider);
    final PasskeyRequest request;
    try {
      request = await api.startAddingPasskey(widget.account);
    } on AuthFailure catch (failure) {
      if (failure != AuthFailure.loginTooOld) rethrow;
      // The page that opens says why.
      return openPage(AppRoute.logIn);
    }
    final answer = await passkeys.create(request.options);
    if (answer == null) return;
    await api.addPasskey(
      widget.account,
      challenge: request.challenge,
      answer: answer,
    );
    logEvent(UsageEvent.passkeyAdded);
    if (mounted) _reload();
  });

  Future<void> _delete(Passkey passkey) async {
    final isDeleted = await showConfirmDialog(
      context,
      title: 'Delete passkey?',
      message: 'You cannot log in with it then. Delete it in your password manager too.',
      confirmLabel: 'Delete',
    );
    if (!isDeleted || !mounted) return;
    await send((api) async {
      await api.deletePasskey(widget.account, passkey.passkeyId);
      logEvent(UsageEvent.passkeyDeleted);
      if (mounted) _reload();
    });
  }

  @override
  Widget build(BuildContext context) => AccountPage(
    title: 'Passkeys',
    note: 'Log in with your fingerprint, face or screen lock, with no password and no code.',
    isSending: isSending,
    children: switch (ref.watch(passkeyListProvider(widget.account))) {
      AsyncData(value: final saved) => [
        for (final passkey in saved)
          FieldRow(
            label: passkey.name,
            icon: Icons.key_outlined,
            inset: 0,
            value: fullDate(passkey.createdAt),
            onTap: () => _delete(passkey),
          ),
        if (saved.isNotEmpty) ...[
          const SizedBox(height: space8),
          const HintText('Tap a passkey to delete it.'),
        ],
        const SizedBox(height: space24),
        SubmitButton(label: 'Add passkey', onTap: _add, state: uncheckedState),
      ],
      AsyncError() => [LoadRetry(onPressed: _reload)],
      _ => const [],
    },
  );
}
