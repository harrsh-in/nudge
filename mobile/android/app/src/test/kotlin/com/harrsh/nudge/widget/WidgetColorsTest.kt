package com.harrsh.nudge.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WidgetColorsTest {
    @Test
    fun `reads a saved theme`() {
        for (theme in WidgetTheme.entries) assertEquals(theme, WidgetTheme.of(theme.name))
    }

    @Test
    fun `follows the phone with no theme or an unknown one`() {
        for (name in listOf(null, "", "dark", "BLUE")) assertEquals(WidgetTheme.SYSTEM, WidgetTheme.of(name))
    }

    @Test
    fun `P1 to P3 have their own color, the default priority none`() {
        for (palette in listOf(lightPalette, darkPalette)) {
            assertEquals(
                listOf(palette.failed to palette.failedSoft, palette.orange to palette.orangeSoft, palette.pending to palette.pendingSoft),
                (1..3).map(palette::ofPriority),
            )
            for (priority in listOf(0, 4, 5)) assertNull(palette.ofPriority(priority))
        }
    }

    @Test
    fun `each status has its own color`() {
        for (palette in listOf(lightPalette, darkPalette)) {
            assertEquals(
                Status.entries.size,
                Status.entries
                    .map { palette.of(it) }
                    .toSet()
                    .size,
            )
        }
    }
}
