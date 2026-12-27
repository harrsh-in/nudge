import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/widgets/cloud_painter.dart';
import 'package:nudge/core/widgets/dash_painter.dart';

// The cloud of the server over the phone. Data runs down between them on its own (user choice), and stands still when the phone asks for reduced motion. With [isCut] the link is one line with a cross, as nothing gets through (user choice). It shows no items, as nobody knows yet what the account has (user choice).
class CloudToPhone extends StatefulWidget {
  const CloudToPhone({required this.isCut, super.key});

  final bool isCut;

  @override
  State<CloudToPhone> createState() => _CloudToPhoneState();
}

class _CloudToPhoneState extends State<CloudToPhone>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: dashDuration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(CloudToPhone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isCut != widget.isCut) _run();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _run() {
    if (widget.isCut || MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else {
      _controller.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final wire = Expanded(
      child: Container(width: space2, color: colors.muted),
    );
    // Only a picture: the text under it says what happens.
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Column(
          spacing: space8,
          children: [
            CustomPaint(
              size: const Size(cloudWidth, cloudHeight),
              painter: CloudPainter(colors.muted),
            ),
            if (widget.isCut)
              SizedBox(
                height: linkSize,
                child: Column(
                  spacing: space8,
                  children: [
                    wire,
                    Icon(
                      Icons.close,
                      size: largeIconSize,
                      color: colors.failedSolid,
                    ),
                    wire,
                  ],
                ),
              )
            else
              CustomPaint(
                size: const Size.square(linkSize),
                painter: DashPainter(_controller, colors.highlight),
              ),
            // Thin lines and a speaker slot: the phone icons of Material look heavy at this size (user choice).
            Container(
              width: drawnPhoneWidth,
              height: drawnPhoneHeight,
              padding: const EdgeInsets.all(space8),
              alignment: Alignment.topCenter,
              decoration: BoxDecoration(
                border: Border.all(color: colors.muted, width: space2),
                borderRadius: corners,
              ),
              child: Container(
                width: space16,
                height: space2,
                color: colors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
