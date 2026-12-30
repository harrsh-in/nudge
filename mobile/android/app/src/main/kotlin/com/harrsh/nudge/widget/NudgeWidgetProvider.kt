package com.harrsh.nudge.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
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
    }

    override fun onDeleted(
        context: Context,
        appWidgetIds: IntArray,
    ) = WidgetStore(context).forget(appWidgetIds)
}
