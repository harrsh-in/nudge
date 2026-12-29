import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:nudge/core/secure_storage.dart';
import 'package:nudge/core/usage_data/collection.dart';

const _key = 'entitlement';
// Apart from the plan, so keeping the time never writes over a newer plan.
const _seenKey = 'entitlement_seen_at';

// With these there is access until `paidUntil`. Pending is not paid yet, and a hold, a pause or a refund locks at once.
const _paidStatuses = {'active', 'grace', 'canceled', 'expired'};

// The plans Google Play sells, each with how often it is paid. The names are the ones of the server.
enum Plan {
  monthly('Monthly', 'month'),
  yearly('Yearly', 'year'),
  // Paid once.
  lifetime('Lifetime', null);

  const Plan(this.label, this.period);

  final String label;
  final String? period;

  // [price] is the one of Google Play, with its currency.
  String priced(String price) => switch (period) {
    final every? => '$price / $every',
    null => '$price once',
  };
}

// What the server says the account has bought, as kept on the phone for when it is offline.
class Entitlement {
  Entitlement.fromJson(Map<String, Object?> json, {this.seenAt})
    : plan = Plan.values.byName(json['plan'] as String),
      status = json['status'] as String,
      paidUntil = switch (json['paidUntil']) {
        final String time => DateTime.parse(time),
        _ => null,
      },
      isRenewing = json['isRenewing'] as bool;

  final Plan plan;
  final String status;
  final DateTime? paidUntil;
  final bool isRenewing;
  // The latest time this phone has seen, or the server has stated. Null for a plan that never ends, and before the first time.
  final DateTime? seenAt;

  // What decides whether Pro is on. All that changes with no new plan is the time seen.
  Object get terms => (plan, status, paidUntil, isRenewing);

  // [time], or the time seen when that is later: a clock set back brings nothing back (user choice).
  DateTime clockAt(DateTime time) => switch (seenAt) {
    final seen? when seen.isAfter(time) => seen,
    _ => time,
  };

  // The last paid day, on this phone. Null for lifetime.
  DateTime? get lastDay => switch (paidUntil?.toLocal()) {
    final time? => DateTime(time.year, time.month, time.day),
    null => null,
  };

  // The moment that ends the access: the paid time Google states, for a renewing plan too, offline or not (user choice). Null for lifetime, which never ends.
  DateTime? get endsAt =>
      plan == Plan.lifetime ? null : paidUntil?.toLocal() ?? DateTime(0);

  // A payment that Google has not confirmed yet.
  bool get isPending => status == 'pending';

  // Refunded or taken back, so it gives nothing.
  bool get isRevoked => status == 'revoked';

  // Lifetime, while a subscription still charges beside it.
  bool get isChargedTwice => plan == Plan.lifetime && isRenewing;

  // The paid time of a renewing plan is over, so the server knows whether it renewed.
  bool isRenewalDueAt(DateTime time) =>
      isRenewing && _paidStatuses.contains(status) && !hasAccessAt(time);

  bool hasAccessAt(DateTime time) =>
      _paidStatuses.contains(status) &&
      switch (endsAt) {
        final end? => clockAt(time).isBefore(end),
        null => true,
      };

  Map<String, Object?> toJson() => {
    'plan': plan.name,
    'status': status,
    'paidUntil': paidUntil?.toIso8601String(),
    'isRenewing': isRenewing,
  };
}

Future<Entitlement?> readEntitlement() async => switch (await secureStorage
    .read(key: _key)) {
  final saved? => Entitlement.fromJson(
    jsonDecode(saved) as Map<String, Object?>,
    seenAt: DateTime.tryParse(await secureStorage.read(key: _seenKey) ?? ''),
  ),
  null => null,
};

// A time seen of [entitlement], such as the one of the server, takes the place of the kept one.
Future<void> saveEntitlement(Entitlement? entitlement) async {
  if (entitlement == null) {
    await secureStorage.delete(key: _key);
    await secureStorage.delete(key: _seenKey);
    return;
  }
  await secureStorage.write(key: _key, value: jsonEncode(entitlement));
  if (entitlement.seenAt case final seen?) await _saveSeen(seen);
}

Future<void> _saveSeen(DateTime time) =>
    secureStorage.write(key: _seenKey, value: time.toUtc().toIso8601String());

// The saved plan, with the time seen moved on to now, a minute at a time. A plan that never ends needs none.
Future<Entitlement?> readAndKeepTime() async {
  final saved = await readEntitlement();
  final now = clock.now();
  if (saved == null ||
      saved.endsAt == null ||
      now.difference(saved.seenAt ?? DateTime(0)) <
          const Duration(minutes: 1)) {
    return saved;
  }
  try {
    await _saveSeen(now);
  } on PlatformException catch (error, stack) {
    // The plan can still be read, and the next minute tries again.
    reportError(error, stack);
    return saved;
  }
  return Entitlement.fromJson(saved.toJson(), seenAt: now);
}

// The saved one, only while it gives Pro.
Future<Entitlement?> readPro() async => switch (await readAndKeepTime()) {
  final saved? when saved.hasAccessAt(clock.now()) => saved,
  _ => null,
};
