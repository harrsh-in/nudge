package com.harrsh.nudge.widget

// Which tags of a row go on which line, as a widget has no layout that wraps. No Android class, so a test on the computer runs it. A tag wider than [room] has a line of its own.
fun <T> wrapLines(
    tags: List<T>,
    room: Float,
    widthOf: (T) -> Float,
): List<List<T>> {
    val lines = mutableListOf<MutableList<T>>()
    var used = 0f
    for (tag in tags) {
        val width = widthOf(tag)
        used += width
        if (lines.isEmpty() || used > room) {
            lines.add(mutableListOf())
            used = width
        }
        lines.last().add(tag)
    }
    return lines
}
