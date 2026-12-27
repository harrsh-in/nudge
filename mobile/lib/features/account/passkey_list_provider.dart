import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/auth_api.dart';

// The passkeys of an account. Asked again for a new login, and after one is added or deleted.
final passkeyListProvider = FutureProvider.autoDispose
    .family<List<Passkey>, Account>(
      (providerRef, account) =>
          providerRef.watch(authApiProvider).passkeys(account),
      // The user tries again with a button.
      retry: (_, _) => null,
    );
