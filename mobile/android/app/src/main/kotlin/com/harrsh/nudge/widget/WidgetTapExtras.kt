package com.harrsh.nudge.widget

import android.content.Intent

// How a tap travels from the widget to WidgetTapReceiver.kt.
private const val TYPE = "type"
private const val ACTION_ID = "actionId"
private const val DAY = "day"
private const val STATUS = "status"

fun Intent.putTap(tap: Tap): Intent =
    putExtra(TYPE, tap.type.name)
        .putExtra(ACTION_ID, tap.actionId)
        .putExtra(DAY, tap.day)
        .putExtra(STATUS, tap.status?.key)

fun Intent.tap(): Tap? {
    val type = TapType.entries.find { it.name == getStringExtra(TYPE) } ?: return null
    return Tap(type, getStringExtra(ACTION_ID).orEmpty(), getStringExtra(DAY).orEmpty(), Status.of(getStringExtra(STATUS)))
}
