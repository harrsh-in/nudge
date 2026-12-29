import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'habit_fixtures.dart';

// The morning every widget test starts on, whatever day it is run on: the Tuesday of `testToday`, in the middle of its week, so a result never depends on the calendar.
final testNow = testToday.add(const Duration(hours: 10));

// [action] as if it were [now]. A fixed time: it does not move on.
T at<T>(DateTime now, T Function() action) =>
    withClock(Clock.fixed(now), action);

// Starts the clock of every widget test on [testNow]. It moves on with `pump`, as usual. Made once, by flutter_test_config.dart.
class FixedClockBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  Future<void> runTest(
    Future<void> Function() testBody,
    VoidCallback invariantTester, {
    String description = '',
  }) => super.runTest(
    () {
      final fake = clock;
      final start = fake.now();
      return withClock(
        Clock(() => testNow.add(fake.now().difference(start))),
        testBody,
      );
    },
    invariantTester,
    description: description,
  );

  // Real async runs outside the zone of the test, so it gets the clock again.
  @override
  Future<T?> runAsync<T>(Future<T> Function() callback) {
    final current = clock;
    return super.runAsync(() => withClock(current, callback));
  }
}
