import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/layout.dart';

// A screen with its content in the middle, which scrolls when it does not fit.
class CenteredPage extends StatelessWidget {
  const CenteredPage({required this.children, this.leading, super.key});

  final List<Widget> children;
  // The button of an app bar. With none there is no bar.
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: leading == null ? null : AppBar(leading: leading),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(sidePadding),
          child: Column(spacing: space12, children: children),
        ),
      ),
    ),
  );
}
