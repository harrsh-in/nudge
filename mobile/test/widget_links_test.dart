import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/active_items.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/pro/apply_item_locks.dart';
import 'package:nudge/core/widget/sync_widget.dart';
import 'package:nudge/core/widget/widget_links.dart';
import 'package:nudge/features/create/create_screen.dart';

import 'fake_phone.dart';
import 'pump_today.dart';

void main() {
  // The app with a numeric habit, then [link] as a tap on the widget leaves it, with %s for the id of the habit.
  Future<void> open(
    WidgetTester tester,
    String? link, {
    double? target = 5,
  }) async {
    final container = await pumpToday(tester, routed: true);
    await addItem(tester, target: target);
    final item = await theItem(tester);
    fakePhone.widgetData[widgetLinkKey] = link?.replaceFirst(
      '%s',
      item.actionId,
    );
    container.listen(widgetLinksProvider, (_, _) {});
    await loadDatabase(tester);
  }

  const amount = 'nudge://widget/amount?actionId=%s&date=2026-12-22';

  testWidgets('opens the number of a numeric item, once', (tester) async {
    await open(tester, amount);

    expect(find.text('Target: 5 km'), findsOneWidget);
    expect(fakePhone.widgetData[widgetLinkKey], isNull);
  });

  testWidgets('opens the form of a new habit', (tester) async {
    await open(tester, 'nudge://widget/new');

    expect(find.byType(CreateScreen), findsOneWidget);
  });

  testWidgets('opens what a tap left while the app was away', (tester) async {
    await open(tester, null);
    expect(dialogField, findsNothing);

    fakePhone.widgetData[widgetLinkKey] = 'nudge://widget/new';
    hideApp(tester);
    resumeApp(tester);
    await loadDatabase(tester);

    expect(find.byType(CreateScreen), findsOneWidget);
  });

  for (final (name, link) in [
    ('a day ahead', 'nudge://widget/amount?actionId=%s&date=2026-12-23'),
    ('no day', 'nudge://widget/amount?actionId=%s'),
    ('an unknown item', 'nudge://widget/amount?actionId=x&date=2026-12-22'),
    ('an unknown address', 'nudge://widget/settings'),
  ]) {
    testWidgets('opens nothing for $name', (tester) async {
      await open(tester, link);

      expect(dialogField, findsNothing);
      expect(find.byType(CreateScreen), findsNothing);
    });
  }

  testWidgets('opens nothing for an item with no number', (tester) async {
    await open(tester, amount, target: null);

    expect(dialogField, findsNothing);
  });

  testWidgets('saves the number typed for a tap on the widget', (tester) async {
    await open(tester, amount);
    await type(tester, dialogField, '3.5');
    await tapAndLoad(tester, find.text('Save'));

    final entry = await tester.runAsync(
      testDatabase.select(testDatabase.entries).getSingle,
    );
    expect((entry?.date, entry?.amount), ('2026-12-22', 3.5));
  });

  testWidgets('opens nothing for a locked item', (tester) async {
    fakePhone.plan = null;
    final container = await pumpToday(tester, routed: true);
    for (var item = 1; item <= freeItemLimit + 1; item++) {
      await addItem(tester, title: 'Item $item', target: 5);
    }
    await tester.runAsync(() => applyItemLocks(testDatabase));
    final locked = await tester.runAsync(lockedItems(testDatabase).getSingle);
    fakePhone.widgetData[widgetLinkKey] = amount.replaceFirst(
      '%s',
      locked!.actionId,
    );
    container.listen(widgetLinksProvider, (_, _) {});
    await loadDatabase(tester);

    expect(dialogField, findsNothing);
  });
}
