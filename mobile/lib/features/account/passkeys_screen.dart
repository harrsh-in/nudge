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
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/checked_request.dart';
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
    with AccountRequest<PasskeysScreen>, CheckedRequest<PasskeysScreen> {
  void _reload() => ref.invalidate(passkeyListProvider(widget.account));

  // A new passkey takes the place of [old] (user choice).
  Future<void> _replace(List<Passkey> old) async {
    final isConfirmed = await showConfirmDialog(
      context,
      title: 'Replace passkey?',
      message: 'The old passkey stops working.',
      confirmLabel: 'Replace',
    );
    if (isConfirmed && mounted) await _add(old: old);
  }

  Future<void> _add({List<Passkey> old = const []}) => send((api) async {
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
    for (final passkey in old) {
      await passkeys.forget(passkey.credentialId);
    }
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
      final passkeys = ref.read(passkeysProvider);
      await api.deletePasskey(widget.account, passkey.passkeyId);
      await passkeys.forget(passkey.credentialId);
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
            onClear: () => _delete(passkey),
            deleteLabel: 'Delete passkey',
          ),
        const SizedBox(height: space24),
        SubmitButton(
          label: saved.isEmpty ? 'Add passkey' : 'Replace passkey',
          onTap: saved.isEmpty ? _add : () => _replace(saved),
          state: sendState,
        ),
      ],
      AsyncError() => [LoadRetry(onPressed: _reload)],
      _ => const [],
    },
  );
}
