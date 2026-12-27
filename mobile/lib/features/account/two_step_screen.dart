import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/tell.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/load_retry.dart';
import 'package:nudge/features/account/password_field.dart';
import 'package:nudge/features/account/submit_button.dart';
import 'package:nudge/features/account/two_step_provider.dart';

// Turns two-step verification on or off. Both need the password.
class TwoStepScreen extends ConsumerStatefulWidget {
  const TwoStepScreen(this.account, {super.key});

  final Account account;

  @override
  ConsumerState<TwoStepScreen> createState() => _TwoStepScreenState();
}

class _TwoStepScreenState extends ConsumerState<TwoStepScreen>
    with AccountRequest<TwoStepScreen> {
  late final _password = newController();

  Future<void> _turnOn() => send((api) async {
    final setup = await api.setUpTwoStep(
      widget.account,
      password: _password.text,
    );
    _password.clear();
    openPage(AppRoute.authenticator, extra: setup);
  });

  Future<void> _turnOff() {
    final notifier = ref.read(accountProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    return send((api) async {
      await notifier.renew(
        api.turnOffTwoStep(widget.account, password: _password.text),
      );
      logEvent(UsageEvent.twoStepDisabled);
      tell(messenger, 'Two-step verification is off.');
      close();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = isTwoStepOnProvider(widget.account);
    final state = ref.watch(provider);
    final problem = passwordProblem(_password.text);
    return AccountPage(
      title: 'Two-step verification',
      note: switch (state) {
        AsyncData(value: true) => 'On. A login with your password also asks for a code of your authenticator app.',
        AsyncData() => 'Off. With it on, a login with your password also asks for a code of an authenticator app.',
        _ => null,
      },
      isSending: isSending,
      children: switch (state) {
        AsyncData(value: final isOn) => [
          PasswordField(
            controller: _password,
            onChanged: (_) => edited(),
            problem: shown([problem]).single,
            onSubmitted: () => submit([problem], isOn ? _turnOff : _turnOn),
          ),
          SubmitButton(
            label: isOn ? 'Turn off' : 'Turn on',
            onTap: () => submit([problem], isOn ? _turnOff : _turnOn),
            state: uncheckedState,
            isDelete: isOn,
          ),
        ],
        AsyncError() => [LoadRetry(onPressed: () => ref.invalidate(provider))],
        _ => const [],
      },
    );
  }
}
