package com.harrsh.nudge.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import es.antonborri.home_widget.HomeWidgetProvider

// Android draws the widget here: when it is added, when the app saves new data, and at the times the app has scheduled.
class NudgeWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        keepWidgetsSteady(context)
        for (appWidgetId in appWidgetIds) redrawWidget(context, appWidgetId)
        // The app keeps no items while there is no widget, so the first one asks for them.
        if (parseSnapshot(widgetData.getString("widget_snapshot_v1", null))?.days.isNullOrEmpty()) saveTapsInBackground(context, waitSeconds = 0)
    }

    // Resized: the tags of the rows wrap to the new width.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) = redrawWidget(context, appWidgetId)

    // The last widget is gone: the app empties the copy it kept for it.
    override fun onDisabled(context: Context) = saveTapsInBackground(context, waitSeconds = 0)

    override fun onDeleted(
        context: Context,
        appWidgetIds: IntArray,
    ) = WidgetStore(context).forget(appWidgetIds)
}
