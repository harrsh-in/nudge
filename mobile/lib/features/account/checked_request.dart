import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/account/play_integrity.dart';
import 'package:nudge/features/account/account_request.dart';

// For the pages whose requests need a proof of Google Play.
mixin CheckedRequest<Page extends ConsumerStatefulWidget>
    on AccountRequest<Page> {
  @override
  void initState() {
    super.initState();
    // The first proof takes some seconds to get ready.
    ref.read(playIntegrityProvider).prepare().ignore();
  }

  // Sends [request], then offers to save what was typed. [savesPassword] is false for a request that sends no password.
  Future<void> sendChecked(
    Future<void> Function(AuthApi api) request, {
    VoidCallback? onLeakAccepted,
    bool savesPassword = true,
  }) => send((api) async {
    await request(api);
    if (savesPassword) savePassword();
  }, onLeakAccepted: onLeakAccepted);
}
