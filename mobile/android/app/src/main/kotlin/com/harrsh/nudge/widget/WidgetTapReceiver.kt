package com.harrsh.nudge.widget

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin

// Every tap on the widget except the one on an empty widget. It answers in native code, so no Dart has to start before the widget changes.
class WidgetTapReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val tap = intent.tap() ?: return
        val appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val store = WidgetStore(context)
        val result = applyTap(store.state(appWidgetId), tap, System.currentTimeMillis())
        store.save(appWidgetId, result)
        redrawWidgets(context, appWidgetId, result.opened)
        result.cancelNotification?.let { FlutterLocalNotificationsPlugin.cancel(context, it) }
        if (result.hasNewEvent) saveTapsInBackground(context)
        if (result.link != null) {
            // Android lets a tap on a widget open the app. The link waits in private storage, not in the intent.
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let(context::startActivity)
        }
    }
}
