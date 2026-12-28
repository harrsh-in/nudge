import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/haptics.dart';
import 'package:nudge/core/layout.dart';

// A button with no fill, as wide as its space: the second choice under a main button, and a link.
class QuietButton extends StatelessWidget {
  const QuietButton(
    this.label, {
    required this.onPressed,
    this.color,
    this.icon,
    this.alignment = Alignment.center,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  // Defaults to the text color.
  final Color? color;
  // In red before the label, which keeps its color, for what takes something away (user choice).
  final IconData? icon;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: color,
      alignment: alignment,
      minimumSize: const Size.fromHeight(tapTargetSize),
      padding: const EdgeInsets.symmetric(horizontal: space4),
    ),
    onPressed: withHaptic(onPressed),
    child: switch (icon) {
      final icon? => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: space8,
        children: [
          Icon(icon, size: mediumIconSize, color: context.colors.failed),
          Flexible(child: Text(label)),
        ],
      ),
      null => Text(label),
    },
  );
}
