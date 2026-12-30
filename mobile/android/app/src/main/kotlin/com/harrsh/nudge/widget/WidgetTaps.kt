package com.harrsh.nudge.widget

// What a tap does, worked out with no Android class, so a test on the computer runs it. WidgetTapReceiver.kt carries it out.
enum class TapType {
    // The mark at the start of a row.
    MARK,
    ROW,

    // One choice under an open row.
    PILL,

    // The arrow under an open row.
    OPEN,
    NEW,
}

// [day] is the day of the list that was on screen, which can be yesterday's until it is drawn again.
data class Tap(
    val type: TapType,
    val actionId: String = "",
    val day: String = "",
    val status: Status? = null,
)

data class WidgetState(
    val snapshot: Snapshot?,
    val events: List<Event>,
    // The row of this widget that is open.
    val expanded: String?,
)

data class TapResult(
    val events: List<Event>,
    val expanded: String?,
    // What the app is to open.
    val link: String? = null,
    // The reminder to take away, as its item no longer waits for it.
    val cancelNotification: Int? = null,
    val hasNewEvent: Boolean = false,
    // The row that just opened, which the list scrolls to so its choices are in sight.
    val opened: String? = null,
)

// The addresses that lib/features/today/widget_links.dart reads.
private const val NEW_LINK = "nudge://widget/new"

private fun itemLink(
    page: String,
    item: Item,
) = "nudge://widget/$page?actionId=${item.actionId}&date=${item.date}"

// A one-off task is only Pending or Done, as in the app.
fun choicesFor(item: Item) = if (item.isOneOff) listOf(Status.PENDING, Status.DONE) else Status.entries

fun applyTap(
    state: WidgetState,
    tap: Tap,
    now: Long,
): TapResult {
    val unchanged = TapResult(state.events, state.expanded)
    if (tap.type == TapType.NEW) return unchanged.copy(link = NEW_LINK)
    val item = itemsOn(state.snapshot, state.events, tap.day, now)?.find { it.actionId == tap.actionId } ?: return unchanged
    // A number is only changed in the dialog of the app.
    if (item.isNumeric) return if (tap.type == TapType.PILL) unchanged else unchanged.copy(link = itemLink("amount", item))
    if (tap.type == TapType.OPEN) return unchanged.copy(expanded = null, link = itemLink("entry", item))
    if (tap.type == TapType.ROW) {
        val row = item.actionId.takeUnless { it == state.expanded }
        return unchanged.copy(expanded = row, opened = row)
    }
    val status =
        if (tap.type == TapType.MARK) {
            if (item.status == Status.PENDING) Status.DONE else Status.PENDING
        } else {
            tap.status?.takeIf { it in choicesFor(item) } ?: return unchanged
        }
    val expanded = if (tap.type == TapType.PILL) null else state.expanded
    if (status == item.status) return unchanged.copy(expanded = expanded)
    val appliedSeq = state.snapshot?.appliedSeq ?: 0
    // What the app has saved is dropped here, the only place that writes the taps.
    val unsaved = state.events.filter { it.seq > appliedSeq }
    val event =
        Event(
            seq = maxOf(appliedSeq, unsaved.maxOfOrNull { it.seq } ?: 0) + 1,
            actionId = item.actionId,
            status = status,
            // Later than the tap before it also when the clock was set back, or the app would keep the older one.
            timestamp = maxOf(now, unsaved.maxOfOrNull { it.timestamp + 1 } ?: 0),
            date = item.date,
        )
    return TapResult(
        events = unsaved + event,
        expanded = expanded,
        cancelNotification = item.notificationId.takeUnless { status == Status.PENDING },
        hasNewEvent = true,
    )
}
