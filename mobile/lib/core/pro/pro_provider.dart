import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/now_provider.dart';
import 'package:nudge/core/pro/entitlement.dart';
import 'package:nudge/core/pro/purchase_api.dart';
import 'package:nudge/core/sync/sync_provider.dart';
import 'package:nudge/core/usage_data/collection.dart';

// What the account has bought, as saved on the phone.
class EntitlementNotifier extends AsyncNotifier<Entitlement?> {
  @override
  Future<Entitlement?> build() {
    // Each minute, so the time seen follows also while the app stays open.
    ref.listen(nowProvider, (_, _) async {
      final saved = await readAndKeepTime();
      if (ref.mounted) state = AsyncData(saved);
    });
    return readAndKeepTime();
  }

  // The time seen moves each minute, and no one has to hear of that. A time that moved back is one the server set right.
  @override
  bool updateShouldNotify(
    AsyncValue<Entitlement?> previous,
    AsyncValue<Entitlement?> next,
  ) {
    final (before, after) = (previous.value, next.value);
    final wasSetBack = switch ((before?.seenAt, after?.seenAt)) {
      (final old?, final seen?) => seen.isBefore(old),
      (final old, _) => old != null,
    };
    return previous.isLoading != next.isLoading ||
        previous.hasError != next.hasError ||
        before?.terms != after?.terms ||
        wasSetBack;
  }

  // Asks the server what the logged-in account has, or [login], which is not saved yet. The saved answer stays when that does not work. True only when the server answered, and there is no Pro.
  Future<bool> refresh([Account? login]) async {
    await future;
    final account = login ?? await ref.read(accountProvider.future);
    if (account == null) return false;
    try {
      final latest = await _ask(
        account,
        (api) => api.entitlement(account),
        isNewLogin: login != null,
      );
      return !(latest?.hasAccessAt(clock.now()) ?? false);
    } on AuthFailure {
      // The saved answer stays.
    } on Object catch (error, stack) {
      reportError(error, stack);
    }
    return false;
  }

  // Tells the server about a purchase of the logged-in account. False when nobody is logged in. Throws an [AuthFailure] when the server does not take it.
  Future<bool> report({
    required String productId,
    required String purchaseToken,
  }) async {
    await future;
    final account = await ref.read(accountProvider.future);
    if (account == null) return false;
    await _ask(
      account,
      (api) => api.report(
        account,
        productId: productId,
        purchaseToken: purchaseToken,
      ),
    );
    return true;
  }

  // Saves what the server answers [request] about [account], and returns it.
  Future<Entitlement?> _ask(
    Account account,
    Future<Entitlement?> Function(PurchaseApi api) request, {
    bool isNewLogin = false,
  }) async {
    bool isCurrent() => ref.read(accountProvider).value?.token == account.token;
    try {
      final latest = await request(ref.read(purchaseApiProvider));
      // A logout or another login can come while the server answers.
      if (isNewLogin || isCurrent()) await saveEntitlement(latest);
      return latest;
    } on AuthFailure catch (failure) {
      // Such as for an account that was deleted, as it was not paid.
      if (failure == AuthFailure.loggedOut && isCurrent()) {
        await ref.read(syncProvider.notifier).endLogin(account);
      }
      rethrow;
    } finally {
      // Also after a failure, as the background task can have saved a newer one.
      state = AsyncData(await readEntitlement());
    }
  }

  Future<void> clear() async {
    await future;
    await saveEntitlement(null);
    state = const AsyncData(null);
  }
}

final entitlementProvider =
    AsyncNotifierProvider<EntitlementNotifier, Entitlement?>(
      EntitlementNotifier.new,
    );

// Whether Pro is on. Watches the minute, as the access ends at a time of the day.
final isProProvider = Provider<bool>((providerRef) {
  providerRef.watch(nowProvider);
  final saved = providerRef.watch(entitlementProvider).value;
  return saved?.hasAccessAt(clock.now()) ?? false;
});
