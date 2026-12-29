import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/pro/entitlement.dart';

import 'fake_phone.dart';
import 'fixed_clock.dart';

// Paid in the afternoon of the 22nd, so that is the last paid day.
final _paidUntil = DateTime(2026, 12, 22, 15, 30);

void main() {
  bool hasAccess(Map<String, Object?> plan, int day, [int hour = 15]) =>
      Entitlement.fromJson(plan).hasAccessAt(DateTime(2026, 12, day, hour));

  for (final isRenewing in [false, true]) {
    final name = isRenewing ? 'a renewing plan' : 'a plan that ends';
    test('access of $name ends at the paid time', () {
      final plan = monthlyPro(_paidUntil, isRenewing: isRenewing);
      expect((hasAccess(plan, 22), hasAccess(plan, 22, 16)), (true, false));
      expect(
        Entitlement.fromJson(plan).isRenewalDueAt(DateTime(2026, 12, 22, 16)),
        isRenewing,
      );
    });
  }

  test('access ends at the paid instant, not a moment before', () {
    final plan = Entitlement.fromJson(monthlyPro(_paidUntil));
    const moment = Duration(milliseconds: 1);
    expect(
      [
        for (final time in [
          _paidUntil.subtract(moment),
          _paidUntil,
          _paidUntil.add(moment),
        ])
          plan.hasAccessAt(time),
      ],
      [true, false, false],
    );
  });

  test('the paid time counts, in whatever zone the server states it', () {
    final plan = Entitlement.fromJson(monthlyPro(_paidUntil.toUtc()));
    expect(plan.endsAt, _paidUntil);
    expect(plan.lastDay, DateTime(2026, 12, 22));
  });

  test('lifetime never ends', () {
    expect(Entitlement.fromJson(lifetimePro).endsAt, isNull);
    expect(hasAccess(lifetimePro, 31), isTrue);
  });

  test('only a paid status gives access', () {
    for (final (status, isPaid) in [
      ('active', true),
      ('grace', true),
      ('canceled', true),
      ('expired', true),
      ('pending', false),
      ('on_hold', false),
      ('paused', false),
      ('revoked', false),
    ]) {
      expect(
        hasAccess(monthlyPro(_paidUntil, status: status), 22),
        isPaid,
        reason: status,
      );
    }
    expect(hasAccess({...lifetimePro, 'status': 'revoked'}, 22), isFalse);
  });

  test('a paid plan with no end has no access', () {
    expect(
      hasAccess({...monthlyPro(_paidUntil), 'paidUntil': null}, 1),
      isFalse,
    );
  });

  group('a clock set back', () {
    const seenKey = 'entitlement_seen_at';
    final plan = Entitlement.fromJson(monthlyPro(_paidUntil));
    final before = _paidUntil.subtract(const Duration(hours: 2));

    Future<bool> hasProAt(DateTime time) =>
        at(time, () async => await readPro() != null);
    DateTime? seen() =>
        DateTime.tryParse(fakePhone.stored[seenKey] ?? '')?.toLocal();

    setUp(() => saveEntitlement(plan));

    test('does not bring an ended plan back', () async {
      expect(await hasProAt(_paidUntil.add(const Duration(hours: 1))), isFalse);
      // Each read is from the phone, as after a restart.
      expect(
        await hasProAt(_paidUntil.subtract(const Duration(days: 30))),
        isFalse,
      );
    });

    test('the time seen moves forward only, a minute at a time', () async {
      for (final (time, kept) in [
        (before, before),
        (before.subtract(const Duration(days: 1)), before),
        (before.add(const Duration(seconds: 30)), before),
        (
          before.add(const Duration(minutes: 1)),
          before.add(const Duration(minutes: 1)),
        ),
      ]) {
        await hasProAt(time);
        expect(seen(), kept, reason: '$time');
      }
    });

    test('the time of the server replaces a time seen too far ahead', () async {
      await hasProAt(DateTime(2030));
      expect(await hasProAt(before), isFalse);

      await saveEntitlement(
        Entitlement.fromJson(monthlyPro(_paidUntil), seenAt: before),
      );

      expect(await hasProAt(before), isTrue);
    });

    test('a read works when the time cannot be kept', () async {
      fakePhone.canStore = false;
      expect(await hasProAt(before), isTrue);
    });

    test('lifetime has no end, so no time is kept', () async {
      await saveEntitlement(Entitlement.fromJson(lifetimePro));
      expect(await hasProAt(before), isTrue);
      expect(seen(), isNull);
    });

    test('a logout forgets the time', () async {
      await hasProAt(before);
      await saveEntitlement(null);
      expect(fakePhone.stored.keys, isNot(contains(seenKey)));
    });
  });

  test('the saved plan is read back, and gives Pro only while it lasts', () {
    final plan = monthlyPro(_paidUntil.toUtc(), isRenewing: true);
    return withClock(Clock.fixed(DateTime(2026, 12, 30)), () async {
      await saveEntitlement(Entitlement.fromJson(plan));
      expect(jsonDecode(fakePhone.stored['entitlement']!), plan);
      expect((await readEntitlement())?.toJson(), plan);
      expect(await readPro(), isNull);
      await saveEntitlement(null);
      expect(await readEntitlement(), isNull);
    });
  });
}
