import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/action_kind.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/edit_amount.dart';
import 'package:nudge/core/entries.dart';
import 'package:nudge/core/open_create.dart';
import 'package:nudge/core/pro/apply_item_locks.dart';
import 'package:nudge/core/router.dart';
import 'package:nudge/core/widget/sync_widget.dart';
import 'package:nudge/features/today/entry_sheet.dart';
import 'package:nudge/features/today/selected_date.dart';

// Opens what a tap on the widget asked for, at the start and on each way back to the front. It comes through private storage, not an intent, as any app can send MainActivity one. The addresses are made in android/.../widget/WidgetTaps.kt.
final widgetLinksProvider = Provider<void>((providerRef) {
  Future<void> openWaiting() async {
    final link = await HomeWidget.getWidgetData<String>(widgetLinkKey);
    if (link == null) return;
    // Gone first, so it never opens twice.
    await HomeWidget.saveWidgetData<String>(widgetLinkKey, null);
    await _open(providerRef, Uri.parse(link));
  }

  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(openWaiting()),
  );
  providerRef.onDispose(lifecycle.dispose);
  unawaited(openWaiting());
});

Future<void> _open(Ref providerRef, Uri uri) async {
  // The app can be starting, with no screen yet.
  await WidgetsBinding.instance.endOfFrame;
  final database = providerRef.read(databaseProvider);
  final context = providerRef
      .read(routerProvider)
      .routerDelegate
      .navigatorKey
      .currentContext;
  if (context == null || !context.mounted) return;
  if (uri.path == '/new') return openCreate(context, ActionKind.habit);
  if (uri.path != '/amount' && uri.path != '/entry') return;
  final actionId = uri.queryParameters['actionId'];
  final day = DateTime.tryParse(uri.queryParameters['date'] ?? '');
  if (actionId == null || day == null || day.isAfter(today())) return;
  final item = await unlockedItem(database, actionId);
  if (item == null) return;
  if (uri.path == '/entry') {
    // The sheet reads the selected date, which for a single task is today, also for a late one.
    providerRef
        .read(selectedDateProvider.notifier)
        .select(item.kind == ActionKind.oneOff ? today() : day);
    if (context.mounted) await showEntrySheet(context, item, day);
    return;
  }
  final entry = await entryOf(database, actionId, day).getSingleOrNull();
  if (item.targetOn(entry) case final target? when context.mounted) {
    await editAmount(
      context,
      database,
      item: item,
      day: day,
      entry: entry,
      target: target,
    );
  }
}
