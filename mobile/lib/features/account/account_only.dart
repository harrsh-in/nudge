import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/is_on_top.dart';

// A page of the logged-in user. Nothing is left to show after a deletion, an ended login or a block, so every such page closes.
class AccountOnly extends ConsumerWidget {
  const AccountOnly(this.builder, {super.key});

  final Widget Function(Account account) builder;

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final account = widgetRef.watch(accountProvider).value;
    if (account != null) return builder(account);
    // `isOnTop` also builds this page again once a dialog over it has closed.
    if (isOnTop(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && isOnTop(context)) {
          Navigator.popUntil(context, (route) => route.isFirst);
        }
      });
    }
    return const SizedBox.shrink();
  }
}
