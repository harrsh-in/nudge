package com.harrsh.nudge.widget

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class WidgetTapReceiverTest {
    private lateinit var phone: WidgetPhone
    private lateinit var alarms: AlarmManager
    private lateinit var notifications: NotificationManager

    // A reminder of the item on its way, and one on screen, as flutter_local_notifications leaves them.
    @Before
    fun addWidgetAndReminder() {
        phone = WidgetPhone()
        alarms = phone.app.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        notifications = phone.app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val reminder =
            PendingIntent.getBroadcast(
                phone.app,
                7,
                Intent(phone.app, ScheduledNotificationReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        alarms.set(AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + 60_000, reminder)
        notifications.notify(7, Notification())
    }

    private fun tap(intent: Intent) {
        WidgetTapReceiver().onReceive(phone.app, intent.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, phone.appWidgetId))
    }

    private fun tap(
        type: TapType,
        status: Status? = null,
        day: String = today,
    ) = tap(Intent().putTap(Tap(type, "h", day, status)))

    private fun events() = parseEvents(phone.data.getString("pending_widget_events", null))

    private fun link() = phone.data.getString("widget_link", null)

    private fun reminders() = shadowOf(alarms).scheduledAlarms.size to shadowOf(notifications).size()

    @Test
    fun `a tick is kept, its save queued and its reminder gone`() {
        phone.show(item())
        tap(TapType.MARK)

        assertEquals(listOf(Status.DONE), events().map { it.status })
        assertEquals(0 to 0, reminders())
        assertEquals(1, phone.queued("widget_taps").size)
        assertNull(shadowOf(phone.app).nextStartedActivity)
    }

    @Test
    fun `back to pending keeps the reminder`() {
        phone.show(item(status = Status.DONE))
        tap(TapType.MARK)

        assertEquals(listOf(Status.PENDING), events().map { it.status })
        assertEquals(1 to 1, reminders())
    }

    @Test
    fun `a row tap only opens the row`() {
        phone.show(item())
        tap(TapType.ROW)

        assertEquals("h", phone.data.getString("widget_expanded_${phone.appWidgetId}", null))
        assertEquals(emptyList<Event>(), events())
        assertEquals(1 to 1, reminders())
        assertEquals(0, phone.queued("widget_taps").size)
    }

    @Test
    fun `a numeric item opens the app, with nothing about it in the intent`() {
        phone.show(item(isNumeric = true))
        tap(TapType.MARK)

        assertEquals("nudge://widget/amount?actionId=h&date=$today", link())
        val opened = shadowOf(phone.app).nextStartedActivity
        assertNotNull(opened)
        assertNull(opened.data)
        assertNull(opened.extras)
        assertEquals(1 to 1, reminders())
    }

    @Test
    fun `the arrow opens the app on the entry, and queues no save`() {
        phone.show(item())
        tap(TapType.OPEN)

        assertEquals("nudge://widget/entry?actionId=h&date=$today", link())
        assertNull(shadowOf(phone.app).nextStartedActivity.extras)
        assertEquals(0, phone.queued("widget_taps").size)
        assertEquals(1 to 1, reminders())
    }

    @Test
    fun `the plus opens the app for a new habit`() {
        phone.show()
        tap(TapType.NEW)

        assertEquals("nudge://widget/new", link())
        assertNotNull(shadowOf(phone.app).nextStartedActivity)
    }

    @Test
    fun `an intent with no tap or a tap of another day changes nothing`() {
        phone.show(item())
        tap(Intent())
        tap(TapType.MARK, day = "2000-01-01")

        assertEquals(emptyList<Event>(), events())
        assertEquals(1 to 1, reminders())
        assertEquals(0, phone.queued("widget_taps").size)
    }

    @Test
    fun `fast taps leave one save queued`() {
        phone.show(item("h"))
        repeat(3) { tap(TapType.MARK) }

        assertEquals(3, events().size)
        assertEquals(1, phone.queued("widget_taps").count { !it.state.isFinished })
    }
}
