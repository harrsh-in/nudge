import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/account/play_integrity.dart';
import 'package:nudge/features/account/account_request.dart';
import 'package:nudge/features/account/submit_button.dart';

// For the pages of a path that works without a login. The server takes the proof of Google Play in place of the security check, and asks for the check only when that does not hold (user choice).
mixin CheckedRequest<Page extends ConsumerStatefulWidget>
    on AccountRequest<Page> {
  // Set while the server asks for the security check: sends the request again with its token.
  ValueChanged<String>? _sendAgain;

  @override
  void initState() {
    super.initState();
    // The first proof takes some seconds to get ready.
    ref.read(playIntegrityProvider).prepare().ignore();
  }

  // A request that waits for the check is dropped, or it would send a value that is only half typed.
  @override
  void edited() {
    _sendAgain = null;
    super.edited();
  }

  // For `SubmitButton`: the security check is in its place while the server asks for it.
  SendState get sendState =>
      (isSending: isSending, error: error, onToken: _sendAgain);

  // Runs [request], again with the token of the security check when the server asks for it. [savesPassword] is false for a request that sends no password.
  Future<void> sendChecked(
    Future<void> Function(AuthApi api, String? check) request, {
    VoidCallback? onLeakAccepted,
    bool savesPassword = true,
    String? check,
  }) {
    _sendAgain = null;
    return send((api) async {
      try {
        await request(api, check);
      } on AuthFailure catch (failure) {
        if (failure != AuthFailure.checkNeeded) rethrow;
        if (mounted) {
          setState(
            () => _sendAgain = (token) => sendChecked(
              request,
              onLeakAccepted: onLeakAccepted,
              savesPassword: savesPassword,
              check: token,
            ),
          );
        }
        return;
      }
      if (savesPassword) savePassword();
    }, onLeakAccepted: onLeakAccepted);
  }
}
