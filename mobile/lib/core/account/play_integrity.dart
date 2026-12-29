import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nudge/core/account/account.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/usage_data/collection.dart';

// The number of the Google Cloud project that Play Console is linked to. It is not a secret. A test sets 0, and the app then asks Google for nothing.
final playCloudProjectProvider = Provider((providerRef) => 104591999823);

final playIntegrityProvider = Provider(
  (providerRef) => PlayIntegrity(providerRef.watch(playCloudProjectProvider)),
);

// The other side is android/app/src/main/kotlin/com/harrsh/nudge/PlayIntegrity.kt.
const _channel = MethodChannel('nudge/integrity');

// The screens of Google on which a user can fix what was refused.
enum PlayFix { getIntegrity, closeScreenApps, getStrongIntegrity }

// Proofs from Google Play that a request comes from this app.
class PlayIntegrity {
  const PlayIntegrity(this._cloudProject);

  final int _cloudProject;

  // Takes some seconds the first time, so it is done before a proof is needed.
  Future<void> prepare() => _ask('prepare', const {});

  // The header with a proof for a request of [method] to [url] with [content]. With [account] the proof works only with that login. Empty when Google Play gives none, and the server decides then.
  Future<Map<String, String>> proofHeader(
    String method,
    Uri url,
    String content, [
    Account? account,
  ]) async {
    final request = [
      method,
      url.path,
      content,
      ?account?.headers['authorization'],
    ].join('\n');
    final token = await _ask('token', {
      'requestHash': '${sha256.convert(utf8.encode(request))}',
    });
    return {'x-integrity-token': ?token};
  }

  // Shows [fix] for the last proof, and ends when the user closes it. Nothing without one.
  Future<void> showFix(PlayFix? fix) async {
    if (fix != null) {
      await _ask('fix', {'fix': fix.name}, hasTimeLimit: false);
    }
  }

  // [hasTimeLimit] is off for a screen that waits for the user.
  Future<String?> _ask(
    String method,
    Map<String, Object> arguments, {
    bool hasTimeLimit = true,
  }) async {
    if (_cloudProject == 0) return null;
    try {
      final answer = _channel.invokeMethod<String>(method, {
        'cloudProject': _cloudProject,
        ...arguments,
      });
      return await (hasTimeLimit ? answer.timeout(requestTimeout) : answer);
    } on Exception catch (exception) {
      logLine('Play Integrity failed', {
        'reason': exception is PlatformException ? exception.code : 'no_answer',
      }, isProblem: true);
      return null;
    }
  }
}
