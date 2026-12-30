package com.harrsh.nudge.widget

// The theme of one widget, chosen in WidgetThemeActivity.kt. The order is the one of its dialog.
enum class WidgetTheme {
    SYSTEM,
    LIGHT,
    DARK,
    ;

    companion object {
        fun of(name: String?) = entries.find { it.name == name } ?: SYSTEM
    }
}

// Copies of lib/core/app_colors.dart, as the widget draws with no Dart. test/app_colors_test.dart compares them.
data class Palette(
    val surface: Long,
    val subtle: Long,
    val border: Long,
    val text: Long,
    val muted: Long,
    val done: Long,
    val doneSoft: Long,
    val failed: Long,
    val failedSoft: Long,
    val pending: Long,
    val pendingSoft: Long,
    val skipped: Long,
    val skippedSoft: Long,
    val orange: Long,
    val orangeSoft: Long,
    val highlight: Long,
    val onHighlight: Long,
    val highlightSoft: Long,
) {
    // The color of priority P1 to P3 and its soft fill, as in the app. Null for the default one.
    fun ofPriority(priority: Int) =
        when (priority) {
            1 -> failed to failedSoft
            2 -> orange to orangeSoft
            3 -> pending to pendingSoft
            else -> null
        }

    // The color of the text and icon of [status], and the soft fill behind them.
    fun of(status: Status) =
        when (status) {
            Status.PENDING -> pending to pendingSoft
            Status.SKIPPED -> skipped to skippedSoft
            Status.DONE -> done to doneSoft
            Status.FAILED -> failed to failedSoft
        }
}

val lightPalette =
    Palette(
        surface = 0xFFFFFFFF,
        subtle = 0xFFE4E6EA,
        border = 0xFF82868F,
        text = 0xFF17181C,
        muted = 0xFF52555D,
        done = 0xFF0A7434,
        doneSoft = 0xFFCDF4D8,
        failed = 0xFFC8141E,
        failedSoft = 0xFFFFDFDE,
        pending = 0xFF855200,
        pendingSoft = 0xFFFFE8A6,
        skipped = 0xFF6A2BC4,
        skippedSoft = 0xFFEBDFFF,
        orange = 0xFFAB4000,
        orangeSoft = 0xFFFFE2D1,
        highlight = 0xFF1F6FEB,
        onHighlight = 0xFFFFFFFF,
        highlightSoft = 0xFFDBE8FF,
    )

val darkPalette =
    Palette(
        surface = 0xFF242529,
        subtle = 0xFF37393F,
        border = 0xFF858993,
        text = 0xFFF5F6F8,
        muted = 0xFFC2C5CC,
        done = 0xFF41DE7E,
        doneSoft = 0xFF0F5230,
        failed = 0xFFFF8F8A,
        failedSoft = 0xFF641322,
        pending = 0xFFFFC233,
        pendingSoft = 0xFF573D00,
        skipped = 0xFFC3A1FF,
        skippedSoft = 0xFF4A2A8C,
        orange = 0xFFFF9647,
        orangeSoft = 0xFF6B2F07,
        highlight = 0xFF1F6FEB,
        onHighlight = 0xFFFFFFFF,
        highlightSoft = 0xFF122B52,
    )
