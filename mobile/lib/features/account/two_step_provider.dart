import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/auth_api.dart';

// Whether a login with the password also asks for a code. Asked again for a new login, as turning it on or off brings one.
final isTwoStepOnProvider = FutureProvider.autoDispose.family<bool, Account>(
  (providerRef, account) =>
      providerRef.watch(authApiProvider).isTwoStepOn(account),
  // The user tries again with a button.
  retry: (_, _) => null,
);
