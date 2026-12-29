import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/haptics.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/widgets/reveal.dart';
import 'package:nudge/features/account/request_error.dart';

// What the button of an account page shows.
typedef SendState = ({bool isSending, String? error});

// The main action of an account page, with why the last try failed above it. It turns while the server answers.
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    required this.label,
    required this.onTap,
    required this.state,
    this.isDelete = false,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final SendState state;
  // Red in place of the accent, as for every delete.
  final bool isDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (:isSending, :error) = state;
    final (fill, ink) = isDelete
        ? (colors.failed, colors.surface)
        : (colors.highlight, colors.onHighlight);
    return Column(
      children: [
        Reveal(
          child: switch (error) {
            final message? => RequestError(message),
            null => null,
          },
        ),
        const SizedBox(height: space4),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: ink,
            // Still the same button while it waits.
            disabledBackgroundColor: fill,
          ),
          onPressed: isSending ? null : withHaptic(onTap),
          child: isSending
              ? SizedBox.square(
                  dimension: largeIconSize,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: ink,
                    semanticsLabel: 'Sending',
                  ),
                )
              : Text(label),
        ),
        const SizedBox(height: space12),
      ],
    );
  }
}
