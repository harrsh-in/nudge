package com.harrsh.nudge.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface

// The Material icons of the app, as the build of Flutter puts them in the APK.
private const val ICON_FONT = "flutter_assets/fonts/MaterialIcons-Regular.otf"
private const val TILE_SIZE = 36
private const val CORNER = 16
private const val SMALL_SIZE = 14

// Draws the category tile and the small icons of the rows from the icon font of the app, so they are the ones the app shows. A picture is made once, as rows share them and the widget goes to the home screen in one small message.
class WidgetIcons(
    private val context: Context,
) {
    private val font by lazy { Typeface.createFromAsset(context.assets, ICON_FONT) }
    private val drawn = mutableMapOf<List<Int>, Bitmap>()

    // As CategoryTile in the app: the icon on a solid square of the category color.
    fun tile(
        icon: Int,
        background: Int,
        color: Int,
    ) = drawn.getOrPut(listOf(icon, background, color)) { draw(TILE_SIZE, icon, 0.6f, color, background) }

    // White, to be tinted where it is shown.
    fun small(icon: Int) = drawn.getOrPut(listOf(icon)) { draw(SMALL_SIZE, icon, 1f, Color.WHITE, null) }

    private fun draw(
        size: Int,
        icon: Int,
        scale: Float,
        color: Int,
        background: Int?,
    ): Bitmap {
        val density = context.resources.displayMetrics.density
        val pixels = (size * density).toInt()
        val bitmap = Bitmap.createBitmap(pixels, pixels, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        if (background != null) {
            paint.color = background
            canvas.drawRoundRect(RectF(0f, 0f, pixels.toFloat(), pixels.toFloat()), CORNER * density, CORNER * density, paint)
        }
        paint.color = color
        paint.typeface = font
        paint.textSize = pixels * scale
        paint.textAlign = Paint.Align.CENTER
        val middle = pixels / 2f - (paint.ascent() + paint.descent()) / 2
        canvas.drawText(String(Character.toChars(icon)), pixels / 2f, middle, paint)
        return bitmap
    }
}
