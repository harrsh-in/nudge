import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/app_route.dart';
import 'package:nudge/core/habit_tab.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/recurrence.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/core/theme_mode.dart';
import 'package:nudge/features/create/save_action.dart';

import 'habit_fixtures.dart';
import 'pump_account.dart';
import 'pump_today.dart' show loadDatabase, sidewaysPhone, useLargeText;

// Every address that needs no `extra`, as a user with one item of each kind reaches it.
List<(AppRoute, Map<String, String>, Map<String, String>)> _pages() => [
  for (final route in [
    AppRoute.today,
    AppRoute.plans,
    AppRoute.settings,
    AppRoute.categories,
    AppRoute.paywall,
    AppRoute.keepItems,
    AppRoute.logIn,
    AppRoute.forgotPassword,
    AppRoute.account,
    AppRoute.changeEmail,
    AppRoute.changePassword,
    AppRoute.deleteAccount,
    AppRoute.passkeys,
    AppRoute.twoStep,
  ])
    (route, {}, {}),
  for (final kind in ActionKind.values)
    (AppRoute.create, {}, {'kind': kind.name}),
  for (final actionId in ['habit', 'recurring'])
    for (final tab in HabitTab.values)
      (AppRoute.habit, {'actionId': actionId}, {'tab': tab.name}),
];

// A logged-in app with one item of each kind, all with the longest texts.
Future<ProviderContainer> _pumpFilled(WidgetTester tester) async {
  final container = await pumpAccount(tester, isLoggedIn: true);
  await tester.runAsync(() async {
    for (final kind in ActionKind.values) {
      await saveAction(
        accountDatabase,
        title: 'W' * titleMaxLength,
        kind: kind,
        start: testToday,
        priority: 1,
        categoryId: 'quit',
        recurrence: const Recurrence(),
        target: kind == ActionKind.oneOff ? null : maxAmount,
        unit: kind == ActionKind.oneOff ? null : 'u' * unitMaxLength,
      );
    }
    // Known ids, for the addresses of the habit screen.
    for (final kind in [ActionKind.habit, ActionKind.recurring]) {
      await accountDatabase.customStatement(
        "UPDATE actions SET action_id = '${kind.name}' WHERE kind = '${kind.name}'",
      );
    }
  });
  return container;
}

// Opens each page in turn, then runs [check] with its address.
Future<void> _visitEach(
  WidgetTester tester,
  ProviderContainer container,
  Future<void> Function(String address) check,
) async {
  final router = container.read(routerProvider);
  for (final (route, pathParameters, queryParameters) in _pages()) {
    router.goNamed(
      route.name,
      pathParameters: pathParameters,
      queryParameters: queryParameters,
    );
    await loadDatabase(tester);
    // Not sent elsewhere, so this page is the one that was drawn.
    expect(router.state.name, route.name);
    await check('${route.name} $pathParameters $queryParameters');
  }
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final size in [const Size(360, 640), sidewaysPhone]) {
      testWidgets(
        'every screen fits long text at 200% on $size, ${mode.name}',
        (tester) async {
          final container = await _pumpFilled(tester);
          await container.read(themeModeProvider.notifier).select(mode);
          useLargeText(tester, size: size);

          await _visitEach(tester, container, (address) async {
            expect(tester.takeException(), isNull, reason: address);
          });
        },
      );
    }
  }

  testWidgets('every screen has tap areas of 48 and a name on each', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final container = await _pumpFilled(tester);

    final problems = <String>[];
    await _visitEach(tester, container, (address) async {
      for (final guideline in [
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        final result = await guideline.evaluate(tester);
        if (!result.passed) problems.add('$address: ${result.reason}');
      }
    });
    expect(problems, isEmpty, reason: problems.join('\n'));
    semantics.dispose();
  });
}
