import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/api_url.dart';
import 'package:nudge/core/usage_data/collection.dart';

// The other side is android/app/src/main/kotlin/com/harrsh/nudge/Passkeys.kt.
const _channel = MethodChannel('nudge/passkeys');

final passkeysProvider = Provider((providerRef) => const Passkeys());

// False below Android 9, where the app shows nothing about passkeys.
final canUsePasskeysProvider = FutureProvider(
  (providerRef) => providerRef.watch(passkeysProvider).isSupported(),
);

// The passkeys of the password manager of the phone. Both calls take the request of the server and give the answer for it, or null when the user closed the dialog. They throw an [AuthFailure].
class Passkeys {
  const Passkeys();

  Future<bool> isSupported() async =>
      await _channel.invokeMethod<bool>('isSupported') ?? false;

  Future<String?> create(String options) => _ask('create', options);

  Future<String?> get(String options) => _ask('get', options);

  // Tells the password manager that the server no longer knows this passkey, so it removes it. Android 14 and older cannot, and nothing is shown either way.
  Future<void> forget(String credentialId) async {
    try {
      await _channel.invokeMethod<void>(
        'forget',
        jsonEncode({'rpId': siteHost, 'credentialId': credentialId}),
      );
    } on PlatformException catch (exception) {
      logLine('Passkey not removed', {
        'reason': exception.message ?? exception.code,
      }, isProblem: true);
    }
  }

  Future<String?> _ask(String method, String options) async {
    try {
      return await _channel.invokeMethod<String>(method, options);
    } on PlatformException catch (exception) {
      if (exception.code == 'cancelled') return null;
      // The type of the Android error, never what the user typed.
      logLine('Passkey failed', {
        'reason': exception.message ?? exception.code,
      }, isProblem: true);
      throw AuthFailure.values.asNameMap()[exception.code] ??
          AuthFailure.passkeyFailed;
    }
  }
}
