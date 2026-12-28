import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/widgets/confirm_dialog.dart';
import 'package:nudge/core/widgets/main_button.dart';
import 'package:nudge/features/account/account_page.dart';
import 'package:nudge/features/account/backup_code_grid.dart';

// Shown when two-step is turned on: the codes that log in without the authenticator app.
class BackupCodesScreen extends StatefulWidget {
  const BackupCodesScreen(this.codes, {super.key});

  final List<String> codes;

  @override
  State<BackupCodesScreen> createState() => _BackupCodesScreenState();
}

class _BackupCodesScreenState extends State<BackupCodesScreen> {
  var _isCopied = false;

  Future<void> _confirmLeave() async {
    final isLeaving = await showConfirmDialog(
      context,
      title: 'Leave without a copy?',
      message: 'Keep a copy outside this phone. Without one you may not get back in, if you lose your authenticator app.',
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
      note: 'If you lose your authenticator app, each code logs you in once. You can see them again in Account.',
      children: [
        BackupCodeGrid(
          widget.codes,
          onCopied: () => setState(() => _isCopied = true),
        ),
        MainButton('Done', onPressed: () => Navigator.maybePop(context)),
      ],
    ),
  );
}
