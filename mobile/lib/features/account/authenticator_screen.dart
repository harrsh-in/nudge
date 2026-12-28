import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/tell.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widgets/hint_text.dart';
import 'package:nudge/core/widgets/link_row.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/checked_request.dart';
import 'package:nudge/features/account/code_field.dart';
import 'package:nudge/features/account/open_authenticator.dart';
import 'package:nudge/features/account/submit_button.dart';
import 'package:qr_flutter/qr_flutter.dart';

const _qrSize = 200.0;

// The second step of turning two-step on: the key goes into an authenticator app, and its first code proves that it is there.
class AuthenticatorScreen extends ConsumerStatefulWidget {
  const AuthenticatorScreen(this.account, this.setup, {super.key});

  final Account account;
  final TwoStepSetup setup;

  @override
  ConsumerState<AuthenticatorScreen> createState() =>
      _AuthenticatorScreenState();
}

class _AuthenticatorScreenState extends ConsumerState<AuthenticatorScreen>
    with
        AccountRequest<AuthenticatorScreen>,
        CheckedRequest<AuthenticatorScreen> {
  late final _code = newController();

  Future<void> _turnOn() => sendChecked((api, check) async {
    final notifier = ref.read(accountProvider.notifier);
    await notifier.renew(
      api.turnOnTwoStep(widget.account, code: _code.text, check: check),
    );
    logEvent(UsageEvent.twoStepEnabled);
    replacePage(AppRoute.backupCodes, extra: widget.setup.backupCodes);
  });

  Future<void> _copyKey() async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(
      ClipboardData(text: widget.setup.uri.queryParameters['secret'] ?? ''),
    );
    tell(messenger, 'Key copied');
  }

  void _submit() => submit([codeProblem(_code.text)], _turnOn);

  @override
  Widget build(BuildContext context) {
    // Dark on white in both themes, as not every camera reads it the other way round.
    const ink = AppColors.light;
    return AccountPage(
      title: 'Add to your app',
      note: 'Add Nudge to your password manager or an authenticator app, then enter the code it shows here.',
      isSending: isSending,
      children: [
        LinkRow(
          label: 'Open authenticator app',
          icon: Icons.phonelink_lock_outlined,
          onTap: () => openAuthenticator(
            ScaffoldMessenger.of(context),
            widget.setup.uri,
          ),
        ),
        LinkRow(
          label: 'Copy key',
          icon: Icons.key_outlined,
          end: Icons.copy_outlined,
          onTap: _copyKey,
        ),
        const SizedBox(height: space12),
        const HintText(
          'Or scan this with another device.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: space12),
        // The painter alone, as the widget of the package cannot say its size to the page.
        Center(
          child: Semantics(
            label: 'QR code with the key',
            child: Container(
              padding: const EdgeInsets.all(space16),
              decoration: BoxDecoration(
                color: ink.surface,
                borderRadius: corners,
              ),
              child: CustomPaint(
                size: const Size.square(_qrSize),
                painter: QrPainter(
                  data: '${widget.setup.uri}',
                  version: QrVersions.auto,
                  eyeStyle: QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: ink.text,
                  ),
                  dataModuleStyle: QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: ink.text,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: space24),
        CodeField(
          controller: _code,
          onChanged: (_) => edited(),
          onFilled: _submit,
          autofocus: false,
          problem: shown([codeProblem(_code.text)]).single,
        ),
        SubmitButton(label: 'Enable', onTap: _submit, state: sendState),
      ],
    );
  }
}
