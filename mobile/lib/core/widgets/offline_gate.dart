import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/internet.dart';
import 'package:nudge/core/is_on_top.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/widgets/centered_page.dart';
import 'package:nudge/core/widgets/cloud_to_phone.dart';
import 'package:nudge/core/widgets/cover_gate.dart';
import 'package:nudge/core/widgets/heading.dart';
import 'package:nudge/core/widgets/leave_button.dart';

// A page that needs the internet: while there is none, one screen covers it and says so, and nothing on it has to be turned off (user choice). Its dialogs close and no keyboard stays (user choice). The page stays alive below, so a request that runs goes on, and it comes back on its own.
class OfflineGate extends ConsumerWidget {
  const OfflineGate({required this.child, this.isClose = false, super.key});

  final Widget child;
  // Whether the page leaves with a cross, not a back arrow.
  final bool isClose;

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final isOffline = widgetRef.watch(isOfflineProvider);
    // A dialog sits above the cover, so it closes, the same as with its Cancel. `isOnTop` also builds this again for a dialog that comes later, such as with a late answer.
    if (isOffline && !isOnTop(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          Navigator.popUntil(context, (route) => route is! PopupRoute);
        }
      });
    }
    return CoverGate(
      isCovered: isOffline,
      cover: CenteredPage(
        leading: LeaveButton(isClose: isClose),
        children: [
          const CloudToPhone(isCut: true),
          const SizedBox(height: space4),
          const Heading(noInternetLabel, textAlign: TextAlign.center),
          Semantics(
            liveRegion: true,
            child: Text(
              'Connect to Wi-Fi or mobile data. This page comes back on its own.',
              style: rowStyle.copyWith(color: context.colors.muted),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
      child: child,
    );
  }
}
