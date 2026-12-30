package com.harrsh.nudge.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WidgetDataTest {
    // As lib/core/widget/widget_snapshot.dart writes it.
    private val json =
        """{"version":1,"appliedSeq":3,"locksAt":null,"days":[{"date":"$TODAY","items":[{"actionId":"h","title":"Read","date":"$TODAY","status":"failed","isOneOff":false,"isNumeric":true,"detail":"0 of 5 km","streak":null,"isGoalMet":false,"isLocking":false,"notificationId":7,"place":0,"priority":2,"kind":"Habit | P2","time":"09:05","reminderIcon":57345,"due":null,"goal":"2 of 3 this week","isGoalReached":true,"icon":57346,"tileColor":4291967021,"iconColor":4294967295}]}]}"""

    @Test
    fun `reads the snapshot of the app`() {
        val snapshot = checkNotNull(parseSnapshot(json))
        assertEquals(3L, snapshot.appliedSeq)
        assertNull(snapshot.locksAt)
        assertEquals(
            listOf(
                item(status = Status.FAILED, isNumeric = true).copy(
                    detail = "0 of 5 km",
                    priority = 2,
                    kind = "Habit | P2",
                    goal = "2 of 3 this week",
                    isGoalReached = true,
                    time = "09:05",
                    reminderIcon = 57345,
                    icon = 57346,
                    // The colors of Dart, larger than an Int holds, come back whole.
                    tileColor = 0xFFD2382D.toInt(),
                    iconColor = -1,
                ),
            ),
            snapshot.days[TODAY],
        )
    }

    @Test
    fun `a snapshot it cannot read is no snapshot`() {
        for (bad in listOf(null, "", "not json", "{}", json.replace("\"version\":1", "\"version\":2"), json.replace("failed", "upcoming"))) {
            assertNull(bad, parseSnapshot(bad))
        }
    }

    @Test
    fun `taps go to storage and back`() {
        val events = listOf(event(), event(seq = 2, status = Status.SKIPPED))
        assertEquals(events, parseEvents(eventsJson(events)))
    }

    @Test
    fun `no taps without data or with broken data`() {
        for (bad in listOf(null, "[]", "not json", """[{"seq":1}]""")) {
            assertEquals(emptyList<Event>(), parseEvents(bad))
        }
    }

    @Test
    fun `a tap not saved yet lies on top, the newest one`() {
        val events = listOf(event(), event(seq = 2, status = Status.SKIPPED))
        assertEquals(listOf(Status.SKIPPED), itemsOn(snapshot(item()), events, TODAY, NOW)?.map { it.status })
    }

    @Test
    fun `a saved tap, one of another day or item changes nothing`() {
        val events = listOf(event(seq = 1), event(seq = 2, date = TOMORROW), event(seq = 3, actionId = "x"))
        assertEquals(listOf(item()), itemsOn(snapshot(item(), appliedSeq = 1), events, TODAY, NOW))
    }

    @Test
    fun `a day the snapshot does not hold has no list`() {
        assertNull(itemsOn(snapshot(item()), emptyList(), TOMORROW, NOW))
        assertNull(itemsOn(null, emptyList(), TODAY, NOW))
        assertEquals(emptyList<Item>(), itemsOn(snapshot(), emptyList(), TODAY, NOW))
    }

    @Test
    fun `locked items leave at the end of Pro, not before`() {
        val data = snapshot(item(), item("x", isLocking = true), locksAt = NOW)
        assertEquals(listOf("h", "x"), itemsOn(data, emptyList(), TODAY, NOW - 1)?.map { it.actionId })
        assertEquals(listOf("h"), itemsOn(data, emptyList(), TODAY, NOW)?.map { it.actionId })
    }

    @Test
    fun `a ticked row stays, and an unticked one goes back to its place at once`() {
        val data =
            snapshot(
                item("a", place = 0),
                item("c", place = 2),
                item("b", status = Status.DONE, place = 1),
                item("d", status = Status.SKIPPED, place = 3),
            )
        val tapped = listOf(event(actionId = "a"), event(seq = 2, actionId = "b", status = Status.PENDING))
        val items = itemsOn(data, tapped, TODAY, NOW).orEmpty()

        assertEquals(listOf("a", "b", "c", "d"), items.map { it.actionId })
        assertEquals(listOf(Status.DONE, Status.PENDING, Status.PENDING, Status.SKIPPED), items.map { it.status })
    }

    @Test
    fun `an unticked row with its goal met without this day stays down`() {
        val data = snapshot(item("a", place = 1), item("b", status = Status.DONE, isGoalMet = true, place = 0))
        val unticked = listOf(event(actionId = "b", status = Status.PENDING))

        assertEquals(listOf("a", "b"), itemsOn(data, unticked, TODAY, NOW)?.map { it.actionId })
    }

    @Test
    fun `progress leaves out what is skipped or has its goal met`() {
        val items =
            listOf(
                item(status = Status.DONE),
                item(status = Status.FAILED),
                item(),
                item(status = Status.SKIPPED),
                item(isGoalMet = true),
                item(status = Status.DONE, isGoalMet = true),
            )
        assertEquals(2 to 4, progressOf(items))
        assertEquals(0 to 0, progressOf(listOf(item(status = Status.SKIPPED))))
    }
}
