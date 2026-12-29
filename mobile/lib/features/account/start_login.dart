import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/account_provider.dart';
import 'package:nudge/core/account/auth_api.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/pro/pro_provider.dart';
import 'package:nudge/core/pro/purchase_api.dart';
import 'package:nudge/core/sync/phone_data.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/features/account/ask_phone_data.dart';

// How a login ended. [again] is one of the logged-in user. [withoutPro] only when the server said so, as a plan that cannot be read is no reason to sell Pro.
enum LoginEnd { closed, again, done, withoutPro }

// Keeps the login of [account] on this phone. A login made again, by the logged-in user, takes the place of the old one, and nothing else changes. Else it comes after the question about the data that is here. Only an account with Pro is asked. The data of the same account goes on with no question, and so does data of nobody when the account [isNew], as that one is empty. A closed question ends the login.
Future<LoginEnd> startLogin(
  BuildContext context,
  WidgetRef widgetRef,
  Account account, {
  bool isNew = false,
}) async {
  final database = widgetRef.read(databaseProvider);
  final api = widgetRef.read(authApiProvider);
  final notifier = widgetRef.read(accountProvider.notifier);
  final entitlement = widgetRef.read(entitlementProvider.notifier);
  if (widgetRef.read(accountProvider).value case final current?) {
    // A passkey says which account it is of, and the password manager can hold another one.
    if (account.userId != current.userId) {
      api.logOut(account).ignore();
      throw AuthFailure.otherAccount;
    }
    await notifier.save(account);
    api.logOut(current).ignore();
    return LoginEnd.again;
  }
  final owner = await dataOwner(database);
  final canAsk = owner == null ? !isNew : owner != account.userId;
  if (canAsk &&
      await hasOwnData(database) &&
      await _hasPro(widgetRef.read(purchaseApiProvider), account)) {
    final choice = context.mounted
        ? await askPhoneData(context, account.email)
        : null;
    logEvent(UsageEvent.phoneDataAnswered, {
      'choice': choice?.name ?? 'closed',
    });
    if (choice == null) {
      api.logOut(account).ignore();
      return LoginEnd.closed;
    }
    if (choice == PhoneData.delete) await eraseData(database);
  }
  // Known before the account is saved, so the download screen comes with no flash of the app.
  final isWithoutPro = await entitlement.refresh(account);
  await notifier.save(account);
  return isWithoutPro ? LoginEnd.withoutPro : LoginEnd.done;
}

// Without Pro nothing comes from the account, so there is nothing to choose: the data stays, and is added when Pro starts (user choice). No answer counts as no Pro, which deletes nothing.
Future<bool> _hasPro(PurchaseApi api, Account account) async {
  final plan = await api
      .entitlement(account)
      .onError<AuthFailure>((_, _) => null);
  return plan?.hasAccessAt(clock.now()) ?? false;
}
