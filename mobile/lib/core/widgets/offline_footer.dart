import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/internet.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/widgets/hairline.dart';
import 'package:nudge/core/widgets/reveal.dart';

// The foot of the tabs: [child], and under it a red line for as long as there is no internet.
class OfflineFooter extends ConsumerWidget {
  const OfflineFooter({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final isOffline = widgetRef.watch(isOfflineProvider);
    final color = context.colors.failed;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          Reveal(
            child: !isOffline
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Column(
                      children: [
                        const Hairline(),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: sidePadding,
                            vertical: space8,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            spacing: space8,
                            children: [
                              Icon(
                                Icons.cloud_off_outlined,
                                size: smallIconSize,
                                color: color,
                              ),
                              Flexible(
                                child: Text(
                                  '$noInternetLabel Some features may not work.',
                                  style: hintStyle.copyWith(color: color),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
