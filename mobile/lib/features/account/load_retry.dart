import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/widgets/load_error.dart';
import 'package:nudge/core/widgets/try_again_button.dart';

// In place of what an account page could not read from the server.
class LoadRetry extends StatelessWidget {
  const LoadRetry({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const LoadError(),
      const SizedBox(height: space12),
      TryAgainButton(onPressed: onPressed),
    ],
  );
}
