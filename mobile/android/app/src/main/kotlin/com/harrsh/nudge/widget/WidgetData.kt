package com.harrsh.nudge.widget

import org.json.JSONArray
import org.json.JSONObject

// What the widget knows, and no Android class, so a test on the computer runs it. The shape of the JSON is made in lib/core/widget/widget_snapshot.dart.
private const val SNAPSHOT_VERSION = 1

// The names are the ones of ItemStatus in the app, in lower case.
enum class Status {
    PENDING,
    SKIPPED,
    DONE,
    FAILED,
    ;

    val key get() = name.lowercase()

    companion object {
        fun of(key: String?) = entries.find { it.key == key }
    }
}

data class Item(
    val actionId: String,
    val title: String,
    // The day a tap marks: a late task keeps its own one.
    val date: String,
    val status: Status,
    val isOneOff: Boolean,
    val isNumeric: Boolean,
    val detail: String,
    val streak: String?,
    // Met without the result of this day, so it still holds after an untick.
    val isGoalMet: Boolean,
    val isLocking: Boolean,
    val notificationId: Int,
    // Its position with every item open.
    val place: Int,
    // The rest only says how the row looks.
    // "Habit | P2".
    val kind: String = "",
    val priority: Int = 4,
    // "09:05", or null with no time.
    val time: String? = null,
    // The icon of its reminder, as a place in the icon font of the app. Null with no reminder.
    val reminderIcon: Int? = null,
    // "Due Dec 22" for a late task.
    val due: String? = null,
    // "2 of 3 this week", green once reached.
    val goal: String? = null,
    val isGoalReached: Boolean = false,
    val icon: Int = 0,
    val tileColor: Int = 0,
    val iconColor: Int = 0,
) {
    // Whether it needs nothing more on this day, as the app sorts it.
    val isFinished get() = status != Status.PENDING || isGoalMet
}

data class Snapshot(
    val appliedSeq: Long,
    val locksAt: Long?,
    val days: Map<String, List<Item>>,
)

// One tap that set a status, kept until the app has saved it.
data class Event(
    val seq: Long,
    val actionId: String,
    val status: Status,
    val timestamp: Long,
    val date: String,
)

private fun <T> JSONArray.map(read: (JSONObject) -> T) = (0 until length()).map { read(getJSONObject(it)) }

private fun JSONObject.textOrNull(name: String) = if (isNull(name)) null else getString(name)

// Null with nothing saved yet, or with data this version cannot read.
fun parseSnapshot(json: String?): Snapshot? =
    runCatching {
        val root = JSONObject(json ?: return null)
        if (root.getInt("version") != SNAPSHOT_VERSION) return null
        Snapshot(
            appliedSeq = root.getLong("appliedSeq"),
            locksAt = if (root.isNull("locksAt")) null else root.getLong("locksAt"),
            days =
                root
                    .getJSONArray("days")
                    .map { day ->
                        day.getString("date") to
                            day.getJSONArray("items").map { item ->
                                Item(
                                    actionId = item.getString("actionId"),
                                    title = item.getString("title"),
                                    date = item.getString("date"),
                                    status = checkNotNull(Status.of(item.getString("status"))),
                                    isOneOff = item.getBoolean("isOneOff"),
                                    isNumeric = item.getBoolean("isNumeric"),
                                    detail = item.getString("detail"),
                                    streak = item.textOrNull("streak"),
                                    isGoalMet = item.getBoolean("isGoalMet"),
                                    isLocking = item.getBoolean("isLocking"),
                                    notificationId = item.getInt("notificationId"),
                                    place = item.getInt("place"),
                                    kind = item.getString("kind"),
                                    priority = item.getInt("priority"),
                                    time = item.textOrNull("time"),
                                    reminderIcon = if (item.isNull("reminderIcon")) null else item.getInt("reminderIcon"),
                                    due = item.textOrNull("due"),
                                    goal = item.textOrNull("goal"),
                                    isGoalReached = item.getBoolean("isGoalReached"),
                                    icon = item.getInt("icon"),
                                    // Dart writes a color as a positive number, larger than an Int holds.
                                    tileColor = item.getLong("tileColor").toInt(),
                                    iconColor = item.getLong("iconColor").toInt(),
                                )
                            }
                    }.toMap(),
        )
    }.getOrNull()

fun parseEvents(json: String?): List<Event> =
    runCatching {
        JSONArray(json ?: "[]").map { event ->
            Event(
                seq = event.getLong("seq"),
                actionId = event.getString("actionId"),
                status = checkNotNull(Status.of(event.getString("status"))),
                timestamp = event.getLong("timestamp"),
                date = event.getString("dateKey"),
            )
        }
    }.getOrDefault(emptyList())

fun eventsJson(events: List<Event>) =
    JSONArray(
        events.map {
            JSONObject()
                .put("seq", it.seq)
                .put("actionId", it.actionId)
                .put("status", it.status.key)
                .put("timestamp", it.timestamp)
                .put("dateKey", it.date)
        },
    ).toString()

// The list of [day] as it shows at [now]: what is locked since Pro ended is gone, and the taps the app has not saved yet lie on top. A ticked row keeps its place until the app has saved the tap and sorted the list again, so it does not move under the finger. One that is open again goes back to its place at once (user choice). Null when the snapshot has no such day.
fun itemsOn(
    snapshot: Snapshot?,
    events: List<Event>,
    day: String,
    now: Long,
): List<Item>? {
    val items = snapshot?.days?.get(day) ?: return null
    val isLocked = snapshot.locksAt?.let { now >= it } ?: false
    val unsaved = events.filter { it.seq > snapshot.appliedSeq }.associateBy { it.actionId to it.date }
    val (open, finished) =
        items
            .filterNot { isLocked && it.isLocking }
            .map { saved -> saved to (unsaved[saved.actionId to saved.date]?.let { saved.copy(status = it.status) } ?: saved) }
            // One ticked since the app sorted the list is still with the open ones.
            .partition { (saved, shown) -> !saved.isFinished || !shown.isFinished }
    return open.map { it.second }.sortedBy { it.place } + finished.map { it.second }
}

// "3 of 6 done", by the rule of the app: a skipped item is left out, and so is one not done whose goal of the period is met.
fun progressOf(items: List<Item>): Pair<Int, Int> {
    val counted = items.filter { it.status != Status.SKIPPED && (it.status == Status.DONE || !it.isGoalMet) }
    return counted.count { it.status == Status.DONE } to counted.size
}
