import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/haptics.dart';

// A tap area with no ripple (user rule) and a light vibration. Its empty parts take taps too.
class Tappable extends StatelessWidget {
  const Tappable({
    required this.onTap,
    required this.child,
    this.hasSemantics = true,
    super.key,
  });

  final VoidCallback? onTap;
  final Widget child;
  // False when a part inside says the tap to screen readers, along with its text.
  final bool hasSemantics;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: !hasSemantics,
    onTap: withHaptic(onTap),
    child: child,
  );
}
