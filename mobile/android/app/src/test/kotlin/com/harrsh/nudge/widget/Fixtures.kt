package com.harrsh.nudge.widget

const val TODAY = "2026-12-22"
const val TOMORROW = "2026-12-23"
const val NOW = 1_000_000L

fun item(
    actionId: String = "h",
    date: String = TODAY,
    status: Status = Status.PENDING,
    isOneOff: Boolean = false,
    isNumeric: Boolean = false,
    isGoalMet: Boolean = false,
    isLocking: Boolean = false,
    place: Int = 0,
) = Item(actionId, "Read", date, status, isOneOff, isNumeric, "", null, isGoalMet, isLocking, notificationId = 7, place = place)

fun snapshot(
    vararg items: Item,
    appliedSeq: Long = 0,
    locksAt: Long? = null,
) = Snapshot(appliedSeq, locksAt, mapOf(TODAY to items.toList()))

fun event(
    seq: Long = 1,
    status: Status = Status.DONE,
    actionId: String = "h",
    date: String = TODAY,
    timestamp: Long = NOW,
) = Event(seq, actionId, status, timestamp, date)
