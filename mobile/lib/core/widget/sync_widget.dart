import 'dart:convert';

import 'package:home_widget/home_widget.dart';
import 'package:nudge/core/app_name.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/dates.dart';
import 'package:nudge/core/widget/widget_events.dart';
import 'package:nudge/core/widget/widget_snapshot.dart';

// The keys of the data shared with the widget (WidgetStore.kt). The snapshot is written only by Dart and the taps only by Kotlin, so no tap gets lost. The link is what a tap wants the app to open.
const widgetSnapshotKey = 'widget_snapshot_v1';
const widgetEventsKey = 'pending_widget_events';
const widgetLinkKey = 'widget_link';

const _provider = '$applicationId.widget.NudgeWidgetProvider';

// Saves the taps of the widget that the database does not hold yet, gives it the data of now and has Android redraw it at each new day and when Pro ends. The copy is not encrypted by the app, so it holds items only while a widget is on a home screen (user choice).
Future<void> syncWidget(AppDatabase database) async {
  final saved = await HomeWidget.getWidgetData<String>(widgetSnapshotKey);
  final appliedSeq = saved == null
      ? 0
      : (jsonDecode(saved) as Map<String, Object?>)['appliedSeq']! as int;
  final events = [
    for (final event in parseWidgetEvents(
      await HomeWidget.getWidgetData<String>(widgetEventsKey),
    ))
      if (event.seq > appliedSeq) event,
  ];
  await applyWidgetEvents(database, events);
  final isShown = (await HomeWidget.getInstalledWidgets()).isNotEmpty;
  final snapshot = await buildWidgetSnapshot(
    database,
    appliedSeq: events.lastOrNull?.seq ?? appliedSeq,
    dayCount: isShown ? widgetDays : 0,
  );
  await HomeWidget.saveWidgetData(widgetSnapshotKey, jsonEncode(snapshot));
  if (!isShown) return;
  await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
  final now = today();
  await HomeWidget.scheduleWidgetUpdates([
    // Built from the parts, so each is midnight also when summer time changes.
    for (var days = 1; days <= widgetDays; days++)
      DateTime(now.year, now.month, now.day + days),
    if (snapshot['locksAt'] case final int locksAt)
      DateTime.fromMillisecondsSinceEpoch(locksAt),
  ], qualifiedAndroidName: _provider);
}
