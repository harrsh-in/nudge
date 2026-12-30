package com.harrsh.nudge.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Looper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlertDialog

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class WidgetThemeActivityTest {
    private lateinit var phone: WidgetPhone

    @Before
    fun addWidget() {
        phone = WidgetPhone()
    }

    private fun open(): WidgetThemeActivity {
        val intent = Intent(phone.app, WidgetThemeActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, phone.appWidgetId)
        return Robolectric.buildActivity(WidgetThemeActivity::class.java, intent).setup().get()
    }

    private val dialog get() = ShadowAlertDialog.getLatestAlertDialog()

    @Test
    fun `saves the chosen theme and says yes to Android`() {
        val activity = open()
        shadowOf(dialog).clickOnItem(2)
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(WidgetTheme.DARK, WidgetStore(phone.app).theme(phone.appWidgetId))
        assertEquals(Activity.RESULT_OK, shadowOf(activity).resultCode)
        assertEquals(true, activity.isFinishing)
    }

    @Test
    fun `closed with no choice it changes nothing`() {
        val activity = open()
        dialog.cancel()
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(WidgetTheme.SYSTEM, WidgetStore(phone.app).theme(phone.appWidgetId))
        assertEquals(Activity.RESULT_CANCELED, shadowOf(activity).resultCode)
        assertEquals(true, activity.isFinishing)
    }

    @Test
    fun `a removed widget keeps nothing`() {
        val store = WidgetStore(phone.app)
        store.saveTheme(phone.appWidgetId, WidgetTheme.LIGHT)
        phone.data
            .edit()
            .putString("widget_expanded_${phone.appWidgetId}", "h")
            .apply()
        NudgeWidgetProvider().onDeleted(phone.app, intArrayOf(phone.appWidgetId))

        assertEquals(WidgetTheme.SYSTEM, store.theme(phone.appWidgetId))
        assertNull(store.state(phone.appWidgetId).expanded)
    }
}
