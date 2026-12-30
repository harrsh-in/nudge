package com.harrsh.nudge.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WidgetTapsTest {
    private fun tap(
        type: TapType,
        item: Item = item(),
        status: Status? = null,
        events: List<Event> = emptyList(),
        expanded: String? = null,
        data: Snapshot = snapshot(item),
    ) = applyTap(WidgetState(data, events, expanded), Tap(type, item.actionId, TODAY, status), NOW)

    @Test
    fun `the mark sets done and takes the reminder away`() {
        val result = tap(TapType.MARK)
        assertEquals(listOf(event()), result.events)
        assertEquals(7, result.cancelNotification)
        assertEquals(true, result.hasNewEvent)
    }

    @Test
    fun `the mark of a done item sets pending and keeps the reminder`() {
        val result = tap(TapType.MARK, item(status = Status.DONE))
        assertEquals(Status.PENDING, result.events.single().status)
        assertNull(result.cancelNotification)
    }

    @Test
    fun `the mark of a skipped or failed item sets pending`() {
        for (status in listOf(Status.SKIPPED, Status.FAILED)) {
            val result = tap(TapType.MARK, item(status = status))
            assertEquals(Status.PENDING, result.events.single().status)
            assertNull(result.cancelNotification)
        }
    }

    @Test
    fun `a fast double tap ends pending, with two taps in order`() {
        val first = tap(TapType.MARK)
        val second = tap(TapType.MARK, events = first.events)
        assertEquals(listOf(Status.DONE, Status.PENDING), second.events.map { it.status })
        assertEquals(listOf(1L, 2L), second.events.map { it.seq })
        assertEquals(listOf(NOW, NOW + 1), second.events.map { it.timestamp })
    }

    @Test
    fun `saved taps are dropped and the count goes on`() {
        val data = snapshot(item(), appliedSeq = 5)
        val result = tap(TapType.MARK, events = listOf(event(seq = 4), event(seq = 5)), data = data)
        assertEquals(listOf(6L), result.events.map { it.seq })
    }

    @Test
    fun `a row tap opens its row, and only one`() {
        assertEquals("h", tap(TapType.ROW).expanded)
        assertEquals("h", tap(TapType.ROW, expanded = "x").expanded)
    }

    @Test
    fun `a tap on the open row closes it`() {
        val result = tap(TapType.ROW, expanded = "h")
        assertNull(result.expanded)
        assertEquals(false, result.hasNewEvent)
    }

    @Test
    fun `only a tap that opens a row scrolls to it`() {
        assertEquals("h", tap(TapType.ROW).opened)
        assertEquals("h", tap(TapType.ROW, expanded = "x").opened)
        for (result in listOf(
            tap(TapType.ROW, expanded = "h"),
            tap(TapType.MARK, expanded = "h"),
            tap(TapType.PILL, status = Status.DONE, expanded = "h"),
            tap(TapType.ROW, item(isNumeric = true)),
        )) {
            assertNull(result.opened)
        }
    }

    @Test
    fun `a choice saves the status and closes the row`() {
        for (status in listOf(Status.SKIPPED, Status.DONE, Status.FAILED)) {
            val result = tap(TapType.PILL, status = status, expanded = "h")
            assertEquals(status, result.events.single().status)
            assertNull(result.expanded)
        }
    }

    @Test
    fun `the choice that is set only closes the row`() {
        val result = tap(TapType.PILL, status = Status.PENDING, expanded = "h")
        assertNull(result.expanded)
        assertEquals(emptyList<Event>(), result.events)
    }

    @Test
    fun `a single task has only pending and done`() {
        val task = item(isOneOff = true)
        assertEquals(listOf(Status.PENDING, Status.DONE), choicesFor(task))
        assertEquals(Status.entries, choicesFor(item()))
        for (status in listOf(Status.SKIPPED, Status.FAILED, null)) {
            assertEquals(false, tap(TapType.PILL, task, status).hasNewEvent)
        }
    }

    @Test
    fun `a numeric item opens its number, and nothing marks it here`() {
        val numeric = item(isNumeric = true)
        for (type in listOf(TapType.MARK, TapType.ROW)) {
            val result = tap(type, numeric)
            assertEquals("nudge://widget/amount?actionId=h&date=$TODAY", result.link)
            assertEquals(false, result.hasNewEvent)
        }
        assertNull(tap(TapType.PILL, numeric, Status.DONE).link)
    }

    @Test
    fun `the arrow opens the entry and closes the row, and saves nothing`() {
        val result = tap(TapType.OPEN, expanded = "h")
        assertEquals("nudge://widget/entry?actionId=h&date=$TODAY", result.link)
        assertNull(result.expanded)
        assertEquals(false, result.hasNewEvent)
        assertNull(result.cancelNotification)
        assertNull(tap(TapType.OPEN, data = snapshot()).link)
    }

    @Test
    fun `a late task is marked on its own day`() {
        assertEquals("2026-12-20", tap(TapType.MARK, item(date = "2026-12-20", isOneOff = true)).events.single().date)
    }

    @Test
    fun `the add button opens a new habit, with nothing saved too`() {
        val result = applyTap(WidgetState(null, emptyList(), null), Tap(TapType.NEW), NOW)
        assertEquals("nudge://widget/new", result.link)
    }

    @Test
    fun `a tap on a row that is gone or locked changes nothing`() {
        val locked = item(isLocking = true)
        for (result in listOf(
            tap(TapType.MARK, data = snapshot()),
            tap(TapType.MARK, data = snapshot(locked, locksAt = NOW), item = locked),
            applyTap(WidgetState(snapshot(item()), emptyList(), null), Tap(TapType.MARK, "h", TOMORROW), NOW),
        )) {
            assertEquals(TapResult(emptyList(), null), result)
        }
    }
}
