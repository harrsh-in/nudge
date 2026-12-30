package com.harrsh.nudge.widget

import android.appwidget.AppWidgetManager
import android.os.Bundle
import android.widget.TextView
import com.harrsh.nudge.R
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class NudgeWidgetProviderTest {
    private lateinit var phone: WidgetPhone

    @Before
    fun addWidget() {
        phone = WidgetPhone()
    }

    private fun update() = NudgeWidgetProvider().onUpdate(phone.app, AppWidgetManager.getInstance(phone.app), intArrayOf(phone.appWidgetId), phone.data)

    private fun runs() = phone.queued("widget_taps").size

    @Test
    fun `a widget with no items asks the app for them`() {
        update()
        assertEquals(1, runs())
    }

    @Test
    fun `an emptied copy asks again`() {
        phone.data
            .edit()
            .putString("widget_snapshot_v1", """{"version":1,"appliedSeq":3,"locksAt":null,"days":[]}""")
            .apply()
        update()
        assertEquals(1, runs())
    }

    @Test
    fun `a widget with its items asks for nothing`() {
        phone.show(item())
        update()
        assertEquals(0, runs())
    }

    @Test
    fun `a resize draws the widget again`() {
        val manager = AppWidgetManager.getInstance(phone.app)
        phone.data
            .edit()
            .remove("widget_snapshot_v1")
            .apply()
        NudgeWidgetProvider().onAppWidgetOptionsChanged(phone.app, manager, phone.appWidgetId, Bundle())

        val view = shadowOf(manager).getViewFor(phone.appWidgetId)
        assertEquals("Open Nudge to set up", view.findViewById<TextView>(R.id.widget_empty).text.toString())
    }

    @Test
    fun `the last widget leaving has the copy emptied`() {
        NudgeWidgetProvider().onDisabled(phone.app)
        assertEquals(1, runs())
    }
}
