import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/widgets/dialog_frame.dart';

import 'fake_server.dart';
import 'habit_fixtures.dart';
import 'pump_account.dart';
import 'pump_today.dart' show loadDatabase, tapAndLoad, waitFor;

void main() {
  Future<void> markDone(WidgetTester tester) async {
    await tester.runAsync(
      () => saveEntry(accountDatabase, 'h', testToday, status: ItemStatus.done),
    );
    await loadDatabase(tester);
  }

  testWidgets('changes made offline go up once the internet is back', (
    tester,
  ) async {
    await pumpAccount(tester, isLoggedIn: true, syncs: true);
    await waitFor(tester, syncDelay);
    fakeServer.isReachable = false;
    await setOnline(tester, isOnline: false);
    await addHabit(tester);
    await markDone(tester);
    await waitFor(tester, syncDelay);
    expect(fakeServer.sync.rows('actions'), isEmpty);

    fakeServer.isReachable = true;
    await setOnline(tester, isOnline: true);
    await waitFor(tester, syncRetryDelay);

    expect(fakeServer.sync.rows('actions'), hasLength(1));
    expect(fakeServer.sync.rows('actionEntries').single['status'], 'done');
    expect(fakeServer.sync.rows('activities'), hasLength(1));
  });

  testWidgets('what was logged out comes back with the next login', (
    tester,
  ) async {
    await pumpAccount(tester, isLoggedIn: true, syncs: true);
    await addHabit(tester);
    await markDone(tester);
    await waitFor(tester, syncDelay);

    await scrollTo(tester, 'Log out');
    await tapAndLoad(tester, find.text('Log out'));
    await tapAndLoad(
      tester,
      find.descendant(
        of: find.byType(DialogFrame),
        matching: find.text('Log out'),
      ),
    );
    expect(await countItems(tester), 0);

    // "Log out" was the last row, and "Log in" is the first.
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await tester.pumpAndSettle();
    await openLogIn(tester);
    fakeServer.answers['/sign-in/email'] = loggedInAnswer;
    await submitAndWait(tester);
    await waitFor(tester, syncDelay);

    expect(find.text('This phone already has data'), findsNothing);
    expect(await countItems(tester), 1);
    final entry = await tester.runAsync(
      accountDatabase.select(accountDatabase.entries).getSingle,
    );
    expect(entry?.status, ItemStatus.done);
  });
}
