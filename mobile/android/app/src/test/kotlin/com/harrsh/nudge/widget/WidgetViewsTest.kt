package com.harrsh.nudge.widget

import android.appwidget.AppWidgetHostView
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.Paint
import android.os.Looper
import android.view.View
import android.widget.AbsListView
import android.widget.ImageView
import android.widget.ListView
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
class WidgetViewsTest {
    private lateinit var phone: WidgetPhone

    @Before
    fun addWidget() {
        phone = WidgetPhone()
    }

    private fun View.text(id: Int) = findViewById<TextView>(id).text.toString()

    private fun View.isShown(id: Int) = findViewById<View>(id).visibility == View.VISIBLE

    private fun header(id: Int) = phone.view<TextView>(id).text.toString()

    @Test
    fun `shows how much is done and every item, in the order of the app`() {
        phone.show(item("a", status = Status.DONE).copy(title = "Run"), item("b").copy(title = "Read"))

        assertEquals("Today", header(R.id.widget_title))
        assertEquals(true, header(R.id.widget_progress).endsWith("| 1 of 2 done"))
        assertEquals(5000, phone.view<ImageView>(R.id.widget_bar_fill).drawable.level)
        assertEquals(listOf("Run", "Read"), phone.rows().map { it.text(R.id.row_title) })
    }

    @Test
    fun `says so when all is done`() {
        phone.show(item(status = Status.DONE))

        assertEquals(true, header(R.id.widget_progress).endsWith("All done for today"))
        assertEquals(10000, phone.view<ImageView>(R.id.widget_bar_fill).drawable.level)
    }

    @Test
    fun `has no bar with nothing to count`() {
        phone.show(item(status = Status.SKIPPED))

        assertEquals(View.GONE, phone.view<View>(R.id.widget_bar).visibility)
    }

    @Test
    fun `with no items it says that nothing is scheduled`() {
        phone.show()

        assertEquals("Nothing scheduled for today", header(R.id.widget_empty))
        assertEquals(View.GONE, phone.view<View>(R.id.widget_list).visibility)
    }

    @Test
    fun `with no data or broken data it asks to open the app`() {
        for (saved in listOf(null, "broken")) {
            phone.data.edit().putString("widget_snapshot_v1", saved).apply()
            redrawWidget(phone.app, phone.appWidgetId)

            assertEquals("Open Nudge to set up", header(R.id.widget_empty))
        }
    }

    @Test
    fun `strikes a done title through, and no other`() {
        phone.show(*Status.entries.map { item(it.key, status = it).copy(title = it.key) }.toTypedArray())

        for (row in phone.rows()) {
            val title = row.findViewById<TextView>(R.id.row_title)
            assertEquals(title.text == "done", title.paintFlags and Paint.STRIKE_THRU_TEXT_FLAG != 0)
            assertEquals(title.text != "pending", row.isShown(R.id.row_icon))
        }
    }

    @Test
    fun `shows the priority, time, due date, number and streak an item has`() {
        phone.show(
            item().copy(priority = 1, time = "09:05", due = "Due Dec 20", detail = "0 of 5 km", streak = "3 days"),
        )

        val row = phone.rows().single()
        assertEquals("P1", row.text(R.id.row_priority))
        assertEquals("9:05 AM", row.text(R.id.row_time).replace('\u202f', ' '))
        assertEquals("Due Dec 20", row.text(R.id.row_due))
        assertEquals("0 of 5 km", row.text(R.id.row_detail))
        assertEquals("3 days", row.text(R.id.row_streak))
    }

    @Test
    fun `shows only the title of an item with nothing else`() {
        phone.show(item())

        val row = phone.rows().single()
        assertEquals(false, row.isShown(R.id.row_times))
        assertEquals(false, row.isShown(R.id.row_meta))
        assertEquals(false, row.isShown(R.id.row_pills))
    }

    private fun choicesShown(row: View) =
        listOf(R.id.pill_pending, R.id.pill_skip, R.id.pill_done, R.id.pill_fail, R.id.pill_open).map { row.isShown(it) }

    @Test
    fun `opens the choices and the arrow under one row, each with its name`() {
        phone.data.edit().putString("widget_expanded_${phone.appWidgetId}", "a").apply()
        phone.show(item("a"), item("b"))

        val (open, closed) = phone.rows()
        assertEquals(true, open.isShown(R.id.row_pills))
        assertEquals(listOf(true, true, true, true, true), choicesShown(open))
        assertEquals(
            listOf("Pending", "Skip", "Done", "Fail", "Open in Nudge"),
            listOf(R.id.pill_pending, R.id.pill_skip, R.id.pill_done, R.id.pill_fail, R.id.pill_open).map { open.findViewById<View>(it).contentDescription },
        )
        assertEquals(false, closed.isShown(R.id.row_pills))
    }

    // The row the list was told to scroll to, 0 when it was told nothing.
    private fun scrolledTo(opened: String?): Int {
        val host = AppWidgetHostView(phone.app)
        val list = widgetViews(phone.app, phone.appWidgetId, opened).apply(phone.app, host).findViewById<ListView>(R.id.widget_list)
        shadowOf(Looper.getMainLooper()).idle()
        return shadowOf(list as AbsListView).smoothScrolledPosition
    }

    @Test
    fun `scrolls to the row that opened, else not at all`() {
        phone.show(*(1..20).map { item("$it") }.toTypedArray())

        assertEquals(12, scrolledTo("13"))
        assertEquals(0, scrolledTo(null))
        assertEquals(0, scrolledTo("gone"))
    }

    @Test
    fun `gives a single task two choices and the arrow, and a numeric item none`() {
        for ((shown, hidden) in listOf(item(isOneOff = true) to false, item(isNumeric = true) to true)) {
            phone.data.edit().putString("widget_expanded_${phone.appWidgetId}", "h").apply()
            phone.show(shown)

            val row = phone.rows().single()
            assertEquals(!hidden, row.isShown(R.id.row_pills))
            if (!hidden) assertEquals(listOf(true, false, true, false, true), choicesShown(row))
        }
    }

    @Test
    fun `colors only the choice that is set`() {
        WidgetStore(phone.app).saveTheme(phone.appWidgetId, WidgetTheme.LIGHT)
        phone.show(item(status = Status.DONE))
        val row = phone.rows().single()

        fun filter(id: Int) = row.findViewById<ImageView>(id).colorFilter

        fun tint(color: Long) = PorterDuffColorFilter(color.toInt(), PorterDuff.Mode.SRC_ATOP)
        assertEquals(tint(lightPalette.done), filter(R.id.pill_done_icon))
        assertEquals(tint(lightPalette.doneSoft), filter(R.id.pill_done_background))
        for ((icon, background) in listOf(R.id.pill_fail_icon to R.id.pill_fail_background, R.id.pill_open_icon to R.id.pill_open_background)) {
            assertEquals(tint(lightPalette.muted), filter(icon))
            assertEquals(tint(lightPalette.subtle), filter(background))
        }
    }

    @Test
    fun `draws each widget in its own theme`() {
        phone.show(item())
        val titleColor = { phone.view<TextView>(R.id.widget_title).currentTextColor }
        for ((theme, palette) in listOf(WidgetTheme.DARK to darkPalette, WidgetTheme.LIGHT to lightPalette)) {
            WidgetStore(phone.app).saveTheme(phone.appWidgetId, theme)
            redrawWidget(phone.app, phone.appWidgetId)

            assertEquals(palette.text.toInt(), titleColor())
        }
    }

    @Test
    fun `keeps a very long list to 100 rows`() {
        phone.show(*(1..120).map { item("$it") }.toTypedArray())

        assertEquals(100, phone.rows().size)
        assertEquals(true, header(R.id.widget_progress).endsWith("| 0 of 120 done"))
    }

    @Test
    fun `keeps one task queued so the widget never flashes, and only one`() {
        phone.show(item())
        redrawWidgets(phone.app)

        assertEquals(1, phone.queued("widget_steady").size)
        assertEquals(0, phone.queued("widget_taps").size)
    }
}
