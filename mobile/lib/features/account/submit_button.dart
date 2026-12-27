import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/haptics.dart';
import 'package:nudge/core/internet.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/widgets/fade_on_change.dart';
import 'package:nudge/core/widgets/reveal.dart';
import 'package:nudge/features/account/request_error.dart';
import 'package:nudge/features/account/turnstile_box.dart';

// What the button of an account page shows. [onToken] is null when no check is needed, or when it is passed.
typedef SendState = ({
  bool isSending,
  String? error,
  ValueChanged<String>? onToken,
});

// The main action of an account page, with why the last try failed above it. It turns while the server answers, and is off with no internet. With `onToken` the security check is in its place until it is passed (user choice).
class SubmitButton extends ConsumerWidget {
  const SubmitButton({
    required this.label,
    required this.onTap,
    required this.state,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final SendState state;

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final colors = context.colors;
    final (:isSending, :error, onToken: check) = state;
    final isOff = isSending || widgetRef.watch(isOfflineProvider);
    // The security check cannot load with no internet.
    final onToken = isOff ? null : check;
    return Column(
      children: [
        Reveal(
          child: switch (error) {
            final message? => RequestError(message),
            null => null,
          },
        ),
        const SizedBox(height: space4),
        FadeOnChange(
          value: onToken == null,
          child: onToken != null
              ? TurnstileBox(onToken: onToken)
              : FilledButton(
                  style: FilledButton.styleFrom(
                    // Still the same button while it waits.
                    disabledBackgroundColor: isSending
                        ? colors.highlight
                        : null,
                  ),
                  onPressed: isOff ? null : withHaptic(onTap),
                  child: isSending
                      ? SizedBox.square(
                          dimension: largeIconSize,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.onHighlight,
                            semanticsLabel: 'Sending',
                          ),
                        )
                      : Text(label),
                ),
        ),
        const SizedBox(height: space12),
      ],
    );
  }
}
