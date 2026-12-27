import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// The other side is InternetStatus.kt.
const internetChannel = EventChannel('nudge/internet');

const noInternetLabel = 'No internet.';

// Whether the internet works. It can be wrong for a moment, and still what needs the internet is covered or off while it says no (user choice).
final isOnlineProvider = StreamProvider<bool>(
  (_) => internetChannel.receiveBroadcastStream().cast<bool>(),
);

// False until Android answers.
final isOfflineProvider = Provider<bool>(
  (providerRef) => !(providerRef.watch(isOnlineProvider).value ?? true),
);
