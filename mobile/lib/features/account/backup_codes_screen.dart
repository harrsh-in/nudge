import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/tell.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/widgets/confirm_dialog.dart';
import 'package:nudge/core/widgets/main_button.dart';
import 'package:nudge/core/widgets/quiet_button.dart';
import 'package:nudge/core/widgets/surface_card.dart';
import 'package:nudge/features/account/account_page.dart';

// Shown once, when two-step is turned on: the codes that log in without the authenticator app.
class BackupCodesScreen extends StatefulWidget {
  const BackupCodesScreen(this.codes, {super.key});

  final List<String> codes;

  @override
  State<BackupCodesScreen> createState() => _BackupCodesScreenState();
}

class _BackupCodesScreenState extends State<BackupCodesScreen> {
  var _isCopied = false;

  Future<void> _copy() async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: widget.codes.join('\n')));
    if (!mounted) return;
    setState(() => _isCopied = true);
    tell(messenger, 'Backup codes copied');
  }

  Future<void> _confirmLeave() async {
    final isLeaving = await showConfirmDialog(
      context,
      title: 'Leave without a copy?',
      message: 'You cannot see these codes again.',
      confirmLabel: 'Leave',
    );
    if (isLeaving && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _isCopied,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmLeave();
    },
    child: AccountPage(
      title: 'Save your backup codes',
      note: 'If you lose your authenticator app, each code logs you in once. You see them only now.',
      children: [
        SurfaceCard(
          child: Padding(
            padding: const EdgeInsets.all(sidePadding),
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              spacing: space24,
              runSpacing: space12,
              children: [
                for (final code in widget.codes)
                  Text(
                    code,
                    style: headingStyle.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: space12),
        QuietButton('Copy codes', onPressed: _copy),
        MainButton('Done', onPressed: () => Navigator.maybePop(context)),
      ],
    ),
  );
}
