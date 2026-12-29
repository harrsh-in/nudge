import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/widgets/bar_button.dart';
import 'package:nudge/core/widgets/dialog_frame.dart';
import 'package:nudge/features/account/account_request.dart';

// For the pages that set a new password, which removes the passkeys on the server (user choice).
mixin CloseWithPasswordChanged<Page extends ConsumerStatefulWidget>
    on AccountRequest<Page> {
  // The page closes first, so its button does not turn behind the dialog.
  void closeWithPasswordChanged() {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    close();
    showDialog<void>(
      context: navigator.context,
      builder: (dialogContext) => DialogFrame(
        title: 'Password changed',
        footer: BarButton(
          'OK',
          color: dialogContext.colors.text,
          onPressed: () => Navigator.pop(dialogContext),
        ),
        padding: const EdgeInsets.all(sidePadding),
        child: const Text(
          'Any passkey was removed, so add a new one in Account. If someone else knew your old password, also set up two-step verification again.',
          style: rowStyle,
        ),
      ),
    ).ignore();
  }
}
