package com.harrsh.nudge.widget

import android.app.Application
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.view.View
import android.widget.ListView
import androidx.work.WorkManager
import androidx.work.testing.WorkManagerTestInitHelper
import com.harrsh.nudge.R
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

// The day the widget draws, as it asks the real clock.
val today: String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

// A phone with the widget on its home screen, showing [items] as the app saves them.
class WidgetPhone {
    val app: Application = RuntimeEnvironment.getApplication()
    val data = HomeWidgetPlugin.getData(app)
    val appWidgetId: Int

    init {
        WorkManagerTestInitHelper.initializeTestWorkManager(app)
        appWidgetId = shadowOf(AppWidgetManager.getInstance(app)).createWidget(NudgeWidgetProvider::class.java, R.layout.widget_frame)
        // A widget with no items yet asks the app for them as it is added, which no test starts from.
        WorkManager
            .getInstance(app)
            .cancelUniqueWork("widget_taps")
            .result
            .get()
        WorkManager
            .getInstance(app)
            .pruneWork()
            .result
            .get()
    }

    fun show(vararg items: Item) {
        data.edit().putString("widget_snapshot_v1", snapshotJson(items.toList())).apply()
        redrawWidget(app, appWidgetId)
    }

    // Drawn as a home screen does it: Android fills a list only inside a widget host.
    fun <T : View> view(id: Int): T = widgetViews(app, appWidgetId).apply(app, AppWidgetHostView(app)).findViewById(id)

    // The rows of the list, drawn.
    fun rows(): List<View> {
        val list = view<ListView>(R.id.widget_list)
        val adapter = list.adapter
        return (0 until adapter.count).map { adapter.getView(it, null, list) }
    }

    fun queued(name: String) = WorkManager.getInstance(app).getWorkInfosForUniqueWork(name).get()

    private fun snapshotJson(items: List<Item>) =
        JSONObject()
            .put("version", 1)
            .put("appliedSeq", 0)
            .put("locksAt", JSONObject.NULL)
            .put(
                "days",
                JSONArray().put(
                    JSONObject().put("date", today).put(
                        "items",
                        JSONArray(
                            items.map {
                                JSONObject()
                                    .put("actionId", it.actionId)
                                    .put("title", it.title)
                                    .put("date", today)
                                    .put("status", it.status.key)
                                    .put("isOneOff", it.isOneOff)
                                    .put("isNumeric", it.isNumeric)
                                    .put("detail", it.detail)
                                    .put("streak", it.streak ?: JSONObject.NULL)
                                    .put("isGoalMet", it.isGoalMet)
                                    .put("isLocking", it.isLocking)
                                    .put("notificationId", it.notificationId)
                                    .put("place", it.place)
                                    .put("kind", it.kind)
                                    .put("goal", it.goal ?: JSONObject.NULL)
                                    .put("isGoalReached", it.isGoalReached)
                                    .put("priority", it.priority)
                                    .put("time", it.time ?: JSONObject.NULL)
                                    .put("reminderIcon", it.reminderIcon ?: JSONObject.NULL)
                                    .put("due", it.due ?: JSONObject.NULL)
                                    .put("icon", it.icon)
                                    .put("tileColor", it.tileColor)
                                    .put("iconColor", it.iconColor)
                            },
                        ),
                    ),
                ),
            ).toString()
}
