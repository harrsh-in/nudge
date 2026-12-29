import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/api_url.dart';
import 'package:nudge/core/open_link.dart';
import 'package:nudge/core/usage_data/collection.dart';

const privacyPolicyLabel = 'Privacy policy';
const refundPolicyLabel = 'Refund policy';

// The page web/public/privacy.html.
Future<void> openPrivacyPolicy(ScaffoldMessengerState messenger) {
  logEvent(UsageEvent.privacyPolicyOpened);
  return _open(messenger, '/privacy');
}

// The page web/public/refunds.html.
Future<void> openRefundPolicy(ScaffoldMessengerState messenger) =>
    _open(messenger, '/refunds');

Future<void> _open(ScaffoldMessengerState messenger, String path) {
  final address = Uri.https(siteHost, path);
  return openLink(
    messenger,
    address,
    failedMessage: 'No browser found. The policy is at $address.',
  );
}
