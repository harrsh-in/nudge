package com.harrsh.nudge.widget

import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.os.Bundle
import android.os.Looper
import android.view.View
import android.view.ViewGroup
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

    private fun View.parts() = (this as ViewGroup).let { group -> (0 until group.childCount).map(group::getChildAt) }

    // The tags under the title, line by line.
    private fun View.lines() = findViewById<View>(R.id.row_lines).parts().map { it.parts() }

    // Android writes a narrow space before AM.
    private fun View.tags() = lines().map { line -> line.map { it.text(R.id.tag_text).replace('\u202f', ' ') } }

    private fun tag(
        row: View,
        text: String,
    ) = row.lines().flatten().single { it.text(R.id.tag_text).replace('\u202f', ' ') == text }

    private fun resize(width: Int) =
        AppWidgetManager.getInstance(phone.app).updateAppWidgetOptions(
            phone.appWidgetId,
            Bundle().apply { putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, width) },
        )

    // Every part laid out, as a home screen of [width] pixels does it.
    private fun View.lay(width: Int = 1000) {
        measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED))
        layout(0, 0, measuredWidth, measuredHeight)
    }

    private val full =
        item().copy(kind = "Habit | P1", time = "09:05", due = "Due Dec 20", goal = "2 of 3 this week", detail = "0 of 5 km", streak = "3 days")

    @Test
    fun `shows how much is done and every item, the finished ones last`() {
        phone.show(item("a", status = Status.DONE).copy(title = "Run"), item("b").copy(title = "Read"))

        assertEquals("Today", header(R.id.widget_title))
        assertEquals(true, header(R.id.widget_progress).endsWith("| 1 of 2 done"))
        assertEquals(5000, phone.view<ImageView>(R.id.widget_bar_fill).drawable.level)
        assertEquals(listOf("Read", "Run"), phone.rows().map { it.text(R.id.row_title) })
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
            phone.data
                .edit()
                .putString("widget_snapshot_v1", saved)
                .apply()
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
    fun `shows the pills, number and streak an item has, in this order`() {
        resize(1000)
        phone.show(full)

        assertEquals(listOf(listOf("Habit | P1", "9:05 AM", "Due Dec 20", "2 of 3 this week", "0 of 5 km", "3 days")), phone.rows().single().tags())
    }

    @Test
    fun `wraps the tags to the width of the widget`() {
        resize(1000)
        phone.show(full)
        val wide = phone.rows().single().tags()
        resize(250)
        val narrow = phone.rows().single().tags()

        assertEquals(1, wide.size)
        assertEquals(true, narrow.size > 1)
        assertEquals(wide.flatten(), narrow.flatten())
    }

    @Test
    fun `gives each tag its whole text on one line, with a shape as large as a pill`() {
        phone.show(full)

        val row = phone.rows().single().apply { lay() }
        for (tag in row.lines().flatten()) {
            val content = tag.findViewById<View>(R.id.tag_content)
            val shape = tag.findViewById<View>(R.id.tag_background)
            assertEquals(1, tag.findViewById<TextView>(R.id.tag_text).lineCount)
            if (tag.isShown(R.id.tag_background)) assertEquals(content.width to content.height, shape.width to shape.height)
        }
    }

    @Test
    fun `drops the tags of the item before from a row used again`() {
        phone.show(item("a").copy(kind = "Recurring task | P2", due = "Due Dec 20"), item("b").copy(kind = "Habit"))
        val list = phone.view<ListView>(R.id.widget_list)

        val row = list.adapter.getView(1, list.adapter.getView(0, null, list), list)

        assertEquals(listOf(listOf("Habit")), row.tags())
    }

    @Test
    fun `tints the pills as the app does`() {
        WidgetStore(phone.app).saveTheme(phone.appWidgetId, WidgetTheme.LIGHT)
        val goal = "2 of 3 this week"
        phone.show(
            item("a").copy(kind = "Task | P2", priority = 2, time = "09:05", due = "Due Dec 20", goal = goal, isGoalReached = true),
            item("b", status = Status.SKIPPED).copy(kind = "Habit", due = "Due Dec 20", goal = goal),
        )
        val (skipped, open) = phone.rows().let { it[1] to it[0] }

        fun assertTint(
            row: View,
            text: String,
            colors: Pair<Long, Long>,
        ) {
            val tag = tag(row, text)
            assertEquals(colors.first.toInt(), tag.findViewById<TextView>(R.id.tag_text).currentTextColor)
            val filter = PorterDuffColorFilter(colors.second.toInt(), PorterDuff.Mode.SRC_ATOP)
            assertEquals(filter, tag.findViewById<ImageView>(R.id.tag_background).colorFilter)
        }
        val grey = lightPalette.muted to lightPalette.subtle
        assertTint(open, "Task | P2", lightPalette.orange to lightPalette.orangeSoft)
        assertTint(open, "9:05 AM", grey)
        assertTint(open, "Due Dec 20", lightPalette.failed to lightPalette.failedSoft)
        assertTint(open, goal, lightPalette.done to lightPalette.doneSoft)
        assertTint(skipped, "Habit", grey)
        assertTint(skipped, "Due Dec 20", grey)
        assertTint(skipped, goal, grey)
    }

    @Test
    fun `shows only the title and the kind of an item with nothing else`() {
        phone.show(item().copy(kind = "Habit"))

        val row = phone.rows().single()
        assertEquals(listOf(listOf("Habit")), row.tags())
        assertEquals(false, row.isShown(R.id.row_pills))
    }

    private fun choicesShown(row: View) = listOf(R.id.pill_pending, R.id.pill_skip, R.id.pill_done, R.id.pill_fail, R.id.pill_open).map { row.isShown(it) }

    @Test
    fun `opens the choices and the arrow under one row, each with its name`() {
        phone.data
            .edit()
            .putString("widget_expanded_${phone.appWidgetId}", "a")
            .apply()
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
            phone.data
                .edit()
                .putString("widget_expanded_${phone.appWidgetId}", "h")
                .apply()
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
