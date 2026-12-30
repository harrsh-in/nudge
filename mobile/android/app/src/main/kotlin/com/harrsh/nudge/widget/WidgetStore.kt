package com.harrsh.nudge.widget

import android.content.Context
import es.antonborri.home_widget.HomeWidgetPlugin

// The data the widget shares with the app (lib/core/widget/sync_widget.dart), and what each widget keeps for itself.
class WidgetStore(
    context: Context,
) {
    private val data = HomeWidgetPlugin.getData(context)

    fun state(appWidgetId: Int) =
        WidgetState(
            snapshot = parseSnapshot(data.getString("widget_snapshot_v1", null)),
            events = parseEvents(data.getString("pending_widget_events", null)),
            expanded = data.getString(expandedKey(appWidgetId), null),
        )

    fun save(
        appWidgetId: Int,
        result: TapResult,
    ) {
        data
            .edit()
            .putString("pending_widget_events", eventsJson(result.events))
            .putString(expandedKey(appWidgetId), result.expanded)
            .apply {
                if (result.link != null) putString("widget_link", result.link)
            }.apply()
    }

    fun theme(appWidgetId: Int) = WidgetTheme.of(data.getString(themeKey(appWidgetId), null))

    fun saveTheme(
        appWidgetId: Int,
        theme: WidgetTheme,
    ) = data.edit().putString(themeKey(appWidgetId), theme.name).apply()

    fun forget(appWidgetIds: IntArray) =
        data
            .edit()
            .apply {
                for (appWidgetId in appWidgetIds) {
                    remove(themeKey(appWidgetId))
                    remove(expandedKey(appWidgetId))
                }
            }.apply()

    private fun themeKey(appWidgetId: Int) = "widget_theme_$appWidgetId"

    private fun expandedKey(appWidgetId: Int) = "widget_expanded_$appWidgetId"
}
