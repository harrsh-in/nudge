package com.harrsh.nudge.widget

import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetWrapTest {
    private fun lines(vararg widths: Int) = wrapLines(widths.toList(), 100f) { it.toFloat() }

    @Test
    fun `keeps on one line what fits`() {
        assertEquals(listOf(listOf(40, 60)), lines(40, 60))
    }

    @Test
    fun `puts what does not fit on the next line, in order`() {
        assertEquals(listOf(listOf(60, 30), listOf(20, 80), listOf(1)), lines(60, 30, 20, 80, 1))
    }

    @Test
    fun `gives a tag wider than the line one of its own`() {
        assertEquals(listOf(listOf(150), listOf(10), listOf(150)), lines(150, 10, 150))
    }

    @Test
    fun `has no line with no tag`() {
        assertEquals(emptyList<List<Int>>(), lines())
    }
}
