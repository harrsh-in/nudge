import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/account/api_client.dart';
import 'package:nudge/core/account/auth_failure.dart';
import 'package:nudge/core/account/play_integrity.dart';
import 'package:nudge/core/account/send_request.dart';
import 'package:nudge/core/pro/entitlement.dart';

final purchaseApiProvider = Provider(
  (providerRef) => PurchaseApi(
    providerRef.watch(apiClientProvider),
    providerRef.watch(playIntegrityProvider),
  ),
);

// The purchase paths of the API. Each call throws an [AuthFailure] when it does not work.
class PurchaseApi {
  const PurchaseApi(this._client, this._integrity);

  final Client _client;
  final PlayIntegrity _integrity;

  // Null when [account] has bought nothing.
  Future<Entitlement?> entitlement(Account account) async => _entitlementIn(
    await sendRequest(
      '/purchases/entitlement',
      (url) => _client.get(url, headers: account.headers),
    ),
  );

  // Gives the purchase of [purchaseToken] to [account], with a proof of Google Play, and answers as [entitlement] does.
  Future<Entitlement?> report(
    Account account, {
    required String productId,
    required String purchaseToken,
  }) async => _entitlementIn(
    await sendRequest('/purchases', (url) async {
      final content = jsonEncode({
        'productId': productId,
        'purchaseToken': purchaseToken,
      });
      return _client.post(
        url,
        headers: {
          ...jsonHeader,
          ...await _integrity.proofHeader('POST', url, content, account),
          ...account.headers,
        },
        body: content,
      );
    }),
  );

  Entitlement? _entitlementIn(Response response) =>
      switch (jsonDecode(response.body)) {
        {'entitlement': final Map<String, dynamic> json} =>
          Entitlement.fromJson(json),
        {'entitlement': null} => null,
        _ => throw AuthFailure.server,
      };
}
