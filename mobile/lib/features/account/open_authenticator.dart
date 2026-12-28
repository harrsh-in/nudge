import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/tell.dart';

// The other side is android/app/src/main/kotlin/com/harrsh/nudge/AuthenticatorLink.kt.
const _channel = MethodChannel('nudge/authenticator');

// Opens [key], an `otpauth` address, in the password manager of the phone, or lets the user pick an app. Says so when no app takes it.
Future<void> openAuthenticator(
  ScaffoldMessengerState messenger,
  Uri key,
) async {
  if (await _channel.invokeMethod<bool>('open', '$key') ?? false) return;
  tell(messenger, 'No authenticator app found. Copy the key instead.');
}
