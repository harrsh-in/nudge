import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/active_items.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/pro/apply_item_locks.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/features/plans/locked_card.dart';

import 'fake_phone.dart';
import 'pump_today.dart';

// Today of a Free user with one habit of each priority in [priorities], each named "Habit" and its place.
Future<ProviderContainer> _pumpFree(
  WidgetTester tester,
  List<int> priorities,
) async {
  fakePhone.plan = null;
  useTallScreen(tester);
  final container = await pumpToday(tester, routed: true);
  for (final (index, priority) in priorities.indexed) {
    await addItem(tester, title: 'Habit $index', priority: priority);
  }
  await _applyLocks(tester);
  return container;
}

// As the app does after each change of the data.
Future<void> _applyLocks(WidgetTester tester) async {
  await tester.runAsync(() => applyItemLocks(testDatabase));
  await loadDatabase(tester);
}

Future<List<String>> _openTitles(WidgetTester tester) async {
  final items = await tester.runAsync(activeItems(testDatabase).get);
  return [for (final item in items!) item.title]..sort();
}

Future<void> _delete(WidgetTester tester, String title) async {
  await deleteBySwipe(tester, title);
  await _applyLocks(tester);
}

Future<void> _undo(WidgetTester tester) async {
  await tapAndLoad(tester, find.text('Undo'));
  await _applyLocks(tester);
}

const _allButLast = ['Habit 0', 'Habit 1', 'Habit 2', 'Habit 3', 'Habit 4'];

void main() {
  testWidgets('a delete at the free limit opens the locked item', (
    tester,
  ) async {
    await _pumpFree(tester, [1, 1, 1, 1, 1, 3]);
    expect(await _openTitles(tester), _allButLast);
    expect(find.text('Habit 5'), findsNothing);

    await _delete(tester, 'Habit 0');
    expect(await _openTitles(tester), [..._allButLast.skip(1), 'Habit 5']);
    expect(find.text('Habit 5'), findsOneWidget);
  });

  testWidgets('Undo of that delete brings back the state before', (
    tester,
  ) async {
    await _pumpFree(tester, [1, 1, 1, 1, 2, 3]);
    // Now it ranks below the locked one.
    await tester.runAsync(
      () =>
          (testDatabase.update(testDatabase.actions)
                ..where((action) => action.title.equals('Habit 4')))
              .write(const ActionsCompanion(priority: Value(4))),
    );
    await loadDatabase(tester);
    expect(await _openTitles(tester), _allButLast);

    await _delete(tester, 'Habit 4');
    await _undo(tester);

    expect(await _openTitles(tester), _allButLast);
  });

  testWidgets('Pro that comes back opens every item', (tester) async {
    final container = await _pumpFree(tester, [1, 1, 1, 1, 1, 3, 4]);
    container.read(routerProvider).goNamed(AppRoute.plans.name);
    await loadDatabase(tester);
    expect(find.byType(LockedCard), findsNWidgets(2));

    fakePhone.plan = lifetimePro;
    await _applyLocks(tester);

    expect(find.byType(LockedCard), findsNothing);
    expect(await _openTitles(tester), hasLength(7));
  });
}
