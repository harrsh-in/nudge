import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/item_status.dart';
import 'package:nudge/core/notifications/overview_time.dart';
import 'package:nudge/core/notifications/snooze_minutes.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/core/theme_mode.dart';
import 'package:nudge/features/create/save_action.dart';
import 'package:nudge/features/today/mark_button.dart';

import 'habit_fixtures.dart';
import 'pump_today.dart';
import 'test_database.dart';

// Everything the app holds in memory goes, only what is in the database stays.
Future<ProviderContainer> _restart(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  container.dispose();
  final next = databaseContainer(testDatabase);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: next,
      child: MaterialApp.router(routerConfig: next.read(routerProvider)),
    ),
  );
  await loadDatabase(tester);
  return next;
}

Future<List<Entry>> _entries(WidgetTester tester) async =>
    (await tester.runAsync(testDatabase.select(testDatabase.entries).get))!;

Future<void> _mark(WidgetTester tester) =>
    tapAndLoad(tester, find.byType(MarkButton));

void main() {
  for (final kind in ActionKind.values) {
    testWidgets('a ${kind.noun} lives through done, undo, delete, restart', (
      tester,
    ) async {
      var container = await pumpToday(tester, routed: true);
      await addItem(tester, title: 'Pay rent', kind: kind);

      await _mark(tester);
      expect((await _entries(tester)).single.status, ItemStatus.done);
      container = await _restart(tester, container);
      expect(find.text('All done for today'), findsOneWidget);

      await _mark(tester);
      expect((await _entries(tester)).single.status, ItemStatus.pending);
      expect(find.text('0 of 1 done'), findsOneWidget);

      await deleteBySwipe(tester, 'Pay rent');
      expect(find.text('Pay rent'), findsNothing);
      await tapAndLoad(tester, find.text('Undo'));
      expect(find.text('Pay rent'), findsOneWidget);

      await deleteBySwipe(tester, 'Pay rent');
      await _restart(tester, container);
      expect(find.text('Pay rent'), findsNothing);
      // A delete is soft: the result stays.
      expect(await _entries(tester), hasLength(1));
    });
  }

  testWidgets('a done task moved to another date is pending there', (
    tester,
  ) async {
    final container = await pumpToday(tester);
    await addItem(tester, title: 'Pay rent', kind: ActionKind.oneOff);
    await _mark(tester);
    final item = await theItem(tester);
    final later = testToday.add(const Duration(days: 2));

    Future<void> moveTo(DateTime date) async {
      await tester.runAsync(
        () => saveAction(
          testDatabase,
          actionId: item.actionId,
          title: item.title,
          kind: item.kind,
          start: date,
          priority: item.priority,
          categoryId: item.categoryId,
          recurrence: const Recurrence(),
        ),
      );
      await selectDay(tester, container, date);
    }

    await moveTo(later);
    expect(find.text('Pay rent'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
    // The result stays on its own date, and counts again once the task is back.
    expect((await _entries(tester)).single.date, isoDate(testToday));
    await moveTo(testToday);
    expect(find.text('All done for today'), findsOneWidget);
  });

  test('the data is on the disk after the database is closed', () async {
    final folder = Directory.systemTemp.createTempSync('nudge');
    addTearDown(() => folder.deleteSync(recursive: true));
    AppDatabase open() =>
        AppDatabase(NativeDatabase(File('${folder.path}/nudge.db')));

    final first = open();
    await first.into(first.actions).insert(habitItem());
    await saveEntry(first, 'h', testToday, status: ItemStatus.done);
    await first.close();
    final again = open();
    addTearDown(again.close);

    expect((await again.select(again.actions).getSingle()).title, 'Read');
    expect(
      (await again.select(again.entries).getSingle()).status,
      ItemStatus.done,
    );
    expect(await again.select(again.activities).get(), hasLength(1));
  });

  test('the settings of the phone are read again after a restart', () async {
    Future<(ThemeMode, int, TimeOfDay?)> read() async {
      final container = ProviderContainer.test();
      return (
        await readThemeMode(),
        await container.read(snoozeMinutesProvider.future),
        await container.read(overviewTimeProvider.future),
      );
    }

    expect(await read(), (ThemeMode.system, 10, defaultOverviewTime));
    final first = ProviderContainer.test();
    await first.read(themeModeProvider.notifier).select(ThemeMode.dark);
    await first.read(snoozeMinutesProvider.notifier).choose(30);
    await first.read(overviewTimeProvider.notifier).choose(null);

    expect(await read(), (ThemeMode.dark, 30, null));
  });
}
