package com.harrsh.nudge.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Paint
import android.net.Uri
import android.os.Build
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import com.harrsh.nudge.R
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

// All rows go to the home screen in one message, which Android keeps small. Finished items are last, so they are the ones left out. The count at the top has them all.
private const val MAX_ROWS = 100

private class Pill(
    val view: Int,
    val background: Int,
    val icon: Int,
    val text: Int,
)

private val pills =
    mapOf(
        Status.PENDING to Pill(R.id.pill_pending, R.id.pill_pending_background, R.id.pill_pending_icon, R.string.status_pending),
        Status.SKIPPED to Pill(R.id.pill_skip, R.id.pill_skip_background, R.id.pill_skip_icon, R.string.status_skip),
        Status.DONE to Pill(R.id.pill_done, R.id.pill_done_background, R.id.pill_done_icon, R.string.status_done),
        Status.FAILED to Pill(R.id.pill_fail, R.id.pill_fail_background, R.id.pill_fail_icon, R.string.status_fail),
    )

// One tag under the title: a pill, as the chips of the app, or plain text.
private class Tag(
    val text: String,
    // The color of the text and icon, and the soft fill of a pill. Grey with none.
    val pick: (Palette) -> Pair<Long, Long>? = { null },
    val isPill: Boolean = true,
    // Puts the picture in the icon of the tag, none with no icon.
    val icon: (RemoteViews.() -> Unit)? = null,
)

// The width to take when Android does not say it: the narrowest the widget can be (nudge_widget_info.xml).
private const val MIN_WIDTH_DP = 250

// Kept free at the end of a line of tags, as the home screen can draw a text a little wider than measured here.
private const val SPARE_DP = 8

private val icons =
    mapOf(
        Status.SKIPPED to R.drawable.ic_widget_remove,
        Status.DONE to R.drawable.ic_widget_check,
        Status.FAILED to R.drawable.ic_widget_close,
    )

// Draws every widget again from what is saved. The one [tapped] also scrolls to the row [opened] there.
fun redrawWidgets(
    context: Context,
    tapped: Int = AppWidgetManager.INVALID_APPWIDGET_ID,
    opened: String? = null,
) {
    val manager = AppWidgetManager.getInstance(context)
    for (appWidgetId in manager.getAppWidgetIds(ComponentName(context, NudgeWidgetProvider::class.java))) {
        redrawWidget(context, appWidgetId, opened.takeIf { appWidgetId == tapped })
    }
}

fun redrawWidget(
    context: Context,
    appWidgetId: Int,
    opened: String? = null,
) {
    AppWidgetManager.getInstance(context).updateAppWidget(appWidgetId, widgetViews(context, appWidgetId, opened))
}

// What one widget shows now.
fun widgetViews(
    context: Context,
    appWidgetId: Int,
    opened: String? = null,
) = WidgetViews(context, appWidgetId).build(opened)

private class WidgetViews(
    private val context: Context,
    private val appWidgetId: Int,
) {
    private val store = WidgetStore(context)
    private val state = store.state(appWidgetId)
    private val theme = store.theme(appWidgetId)
    private val pictures = WidgetIcons(context)
    private val now = Date()
    private val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
    private val tagPaint = Paint().apply { textSize = size(R.dimen.widget_tag_text) }

    // The room of a line of tags, in pixels: the width of the widget less the mark, the tile and the space around them (widget_item.xml).
    private val tagRoom =
        run {
            val width = AppWidgetManager.getInstance(context).getAppWidgetOptions(appWidgetId).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val taken = listOf(R.dimen.widget_mark, R.dimen.widget_tile, R.dimen.widget_row_end, R.dimen.widget_body_end).sumOf { size(it).toDouble() }
            ((if (width > 0) width else MIN_WIDTH_DP) - SPARE_DP) * context.resources.displayMetrics.density - taken.toFloat()
        }

    fun build(opened: String?): RemoteViews {
        val items = itemsOn(state.snapshot, state.events, day, now.time)
        val views = RemoteViews(context.packageName, R.layout.widget_frame)
        header(views, items.orEmpty())

        val isEmpty = items.isNullOrEmpty()
        views.setViewVisibility(R.id.widget_list, if (isEmpty) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_empty, if (isEmpty) View.VISIBLE else View.GONE)
        views.color(R.id.widget_empty, "setTextColor") { it.muted }
        views.setTextViewText(R.id.widget_empty, context.getString(if (items == null) R.string.widget_setup else R.string.widget_nothing))
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            views.setOnClickPendingIntent(R.id.widget_empty, PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE))
        }

        // One broadcast for every tap in the list, with the row filled in, so no screen starts in between.
        views.setPendingIntentTemplate(R.id.widget_list, tapIntent(newTap = false, mutableFlag()))
        val rows =
            RemoteViewsCompat.RemoteCollectionItems
                .Builder()
                .setHasStableIds(true)
                .setViewTypeCount(1)
        for (item in items.orEmpty().take(MAX_ROWS)) rows.addItem(item.actionId.hashCode().toLong(), row(item))
        RemoteViewsCompat.setRemoteAdapter(context, views, appWidgetId, R.id.widget_list, rows.build())
        // After the rows, so it scrolls the list as it is now. It moves only as far as the row needs to be in sight.
        val place = items.orEmpty().indexOfFirst { it.actionId == opened }
        if (place >= 0) views.setScrollPosition(R.id.widget_list, place)
        return views
    }

    // "Today", the date and how much is done with a bar, and the button for a new habit.
    private fun header(
        views: RemoteViews,
        items: List<Item>,
    ) {
        val (done, total) = progressOf(items)
        val date = SimpleDateFormat("EEE, MMM d", Locale.US).format(now)
        views.color(R.id.widget_card, "setColorFilter") { it.surface }
        views.color(R.id.widget_title, "setTextColor") { it.text }
        views.color(R.id.widget_progress, "setTextColor") { it.muted }
        views.setTextViewText(
            R.id.widget_progress,
            when (total) {
                0 -> date
                done -> context.getString(R.string.widget_header, date, context.getString(R.string.widget_all_done))
                else -> context.getString(R.string.widget_header, date, context.getString(R.string.widget_progress, done, total))
            },
        )
        views.color(R.id.widget_bar_track, "setColorFilter") { it.highlightSoft }
        views.color(R.id.widget_bar_fill, "setColorFilter") { it.highlight }
        // A ClipDrawable shows 10000 as the whole of it.
        views.setInt(R.id.widget_bar_fill, "setImageLevel", if (total == 0) 0 else done * 10000 / total)
        views.setViewVisibility(R.id.widget_bar, if (total == 0) View.GONE else View.VISIBLE)
        views.color(R.id.widget_line, "setColorFilter") { it.subtle }
        views.color(R.id.widget_add_disc, "setColorFilter") { it.highlight }
        views.color(R.id.widget_add_icon, "setColorFilter") { it.onHighlight }
        views.setOnClickPendingIntent(R.id.widget_add, tapIntent(newTap = true, PendingIntent.FLAG_IMMUTABLE))
    }

    private fun row(item: Item): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_item)
        val isDone = item.status == Status.DONE
        val isMuted = item.status == Status.SKIPPED || item.status == Status.FAILED
        mark(views, item)

        views.setTextViewText(R.id.row_title, item.title)
        views.color(R.id.row_title, "setTextColor") { if (isDone || isMuted) it.muted else it.text }
        views.setInt(R.id.row_title, "setPaintFlags", Paint.ANTI_ALIAS_FLAG or if (isDone) Paint.STRIKE_THRU_TEXT_FLAG else 0)

        tags(views, item)

        views.setImageViewBitmap(R.id.row_tile, pictures.tile(item.icon, item.tileColor, item.iconColor))
        views.color(R.id.row_line, "setColorFilter") { it.subtle }

        views.setOnClickFillInIntent(R.id.row_mark, fillIn(TapType.MARK, item))
        views.setOnClickFillInIntent(R.id.row_body, fillIn(TapType.ROW, item))
        views.setOnClickFillInIntent(R.id.row_tile, fillIn(TapType.ROW, item))
        choices(views, item)
        return views
    }

    // A ring in the color of the priority while pending, else the disc and icon of the status.
    private fun mark(
        views: RemoteViews,
        item: Item,
    ) {
        val icon = icons[item.status]
        views.setImageViewResource(R.id.row_disc, if (icon == null) R.drawable.widget_ring else R.drawable.widget_disc)
        views.color(R.id.row_disc, "setColorFilter") {
            if (icon == null) it.ofPriority(item.priority)?.first ?: it.border else it.of(item.status).second
        }
        views.setViewVisibility(R.id.row_icon, visibleIf(icon != null))
        if (icon != null) views.setImageViewResource(R.id.row_icon, icon)
        views.color(R.id.row_icon, "setColorFilter") { it.of(item.status).first }
        views.setContentDescription(R.id.row_mark, context.getString(pills.getValue(item.status).text))
    }

    // The bar under the open row. A numeric item has none.
    private fun choices(
        views: RemoteViews,
        item: Item,
    ) {
        views.setViewVisibility(R.id.row_pills, visibleIf(!item.isNumeric && item.actionId == state.expanded))
        val choices = choicesFor(item)
        for ((status, pill) in pills) {
            views.setViewVisibility(pill.view, visibleIf(status in choices))
            val isChosen = status == item.status
            views.color(pill.background, "setColorFilter") { if (isChosen) it.of(status).second else it.subtle }
            views.color(pill.icon, "setColorFilter") { if (isChosen) it.of(status).first else it.muted }
            views.setOnClickFillInIntent(pill.view, fillIn(TapType.PILL, item, status))
        }
        views.color(R.id.pill_open_background, "setColorFilter") { it.subtle }
        views.color(R.id.pill_open_icon, "setColorFilter") { it.muted }
        views.setOnClickFillInIntent(R.id.pill_open, fillIn(TapType.OPEN, item))
    }

    private fun visibleIf(isShown: Boolean) = if (isShown) View.VISIBLE else View.GONE

    // With the 12 or 24 hours of the phone, as the rows of the app.
    private fun timeLabel(time: String): String {
        val (hour, minute) = time.split(":").map { it.toInt() }
        val at =
            Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
            }
        return DateFormat.getTimeFormat(context).format(at.time)
    }

    // The pills of Today, then the number and the streak, in as many lines as the width needs.
    private fun tags(
        views: RemoteViews,
        item: Item,
    ) {
        val tags =
            listOfNotNull(
                Tag(item.kind, { it.ofPriority(item.priority) }),
                item.time?.let { time ->
                    val picture = item.reminderIcon?.let(pictures::small)
                    Tag(timeLabel(time), icon = picture?.let { { setImageViewBitmap(R.id.tag_icon, it) } })
                },
                // Red only while it waits, as in the app.
                item.due?.let { due -> Tag(due, { if (item.status == Status.PENDING) it.of(Status.FAILED) else null }) },
                item.goal?.let { goal -> Tag(goal, { if (item.isGoalReached) it.of(Status.DONE) else null }) },
                item.detail.ifEmpty { null }?.let { Tag(it, isPill = false) },
                item.streak?.let { streak ->
                    Tag(streak, { it.of(Status.DONE) }, isPill = false, icon = { setImageViewResource(R.id.tag_icon, R.drawable.ic_widget_streak) })
                },
            )
        // A row used again still has the lines of the item before.
        views.removeAllViews(R.id.row_lines)
        for (line in wrapLines(tags, tagRoom, ::width)) {
            val lineViews = RemoteViews(context.packageName, R.layout.widget_tag_line)
            for (tag in line) lineViews.addView(R.id.tag_line, view(tag))
            views.addView(R.id.row_lines, lineViews)
        }
    }

    private fun view(tag: Tag) =
        RemoteViews(context.packageName, R.layout.widget_tag).apply {
            setTextViewText(R.id.tag_text, tag.text)
            color(R.id.tag_text, "setTextColor") { tag.pick(it)?.first ?: it.muted }
            setViewVisibility(R.id.tag_icon, visibleIf(tag.icon != null))
            tag.icon?.let {
                it()
                color(R.id.tag_icon, "setColorFilter") { palette -> tag.pick(palette)?.first ?: palette.muted }
            }
            if (tag.isPill) {
                color(R.id.tag_background, "setColorFilter") { tag.pick(it)?.second ?: it.subtle }
            } else {
                // Plain text starts where the pills do.
                setViewVisibility(R.id.tag_background, View.GONE)
                val vertical = (2 * context.resources.displayMetrics.density).toInt()
                setViewPadding(R.id.tag_content, 0, vertical, 0, vertical)
            }
        }

    // How wide [tag] is drawn, with the gap after it (widget_tag.xml).
    private fun width(tag: Tag): Float {
        var width = tagPaint.measureText(tag.text) + size(R.dimen.widget_tag_gap)
        if (tag.isPill) width += 2 * size(R.dimen.widget_tag_side)
        if (tag.icon != null) width += size(R.dimen.widget_tag_icon) + size(R.dimen.widget_tag_icon_gap)
        return width
    }

    // In pixels, a text size with the font size of the phone.
    private fun size(dimen: Int) = context.resources.getDimension(dimen)

    private fun fillIn(
        type: TapType,
        item: Item,
        status: Status? = null,
    ) = Intent().putTap(Tap(type, item.actionId, day, status))

    private fun tapIntent(
        newTap: Boolean,
        mutability: Int,
    ): PendingIntent {
        val intent =
            Intent(context, WidgetTapReceiver::class.java)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
                .setData(Uri.parse("nudge://widget/$appWidgetId/$newTap"))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        if (newTap) intent.putTap(Tap(TapType.NEW))
        return PendingIntent.getBroadcast(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or mutability)
    }

    // Android 12 wants it said. Before that every PendingIntent can be filled in.
    private fun mutableFlag() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0

    // With the theme of the phone, Android 12 and newer keeps both colors and follows a change at once. Before that the widget takes the one of now.
    private fun RemoteViews.color(
        viewId: Int,
        method: String,
        pick: (Palette) -> Long,
    ) {
        if (theme == WidgetTheme.SYSTEM && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setColorInt(viewId, method, pick(lightPalette).toInt(), pick(darkPalette).toInt())
            return
        }
        val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        val isDark = theme == WidgetTheme.DARK || (theme == WidgetTheme.SYSTEM && night == Configuration.UI_MODE_NIGHT_YES)
        setInt(viewId, method, pick(if (isDark) darkPalette else lightPalette).toInt())
    }
}
