package com.harrsh.nudge.widget

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import com.harrsh.nudge.R

// Chooses the theme of one widget, from the menu of the widget. Only Android opens it.
class WidgetThemeActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val answer = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        // Android drops a widget that is being added unless the answer is a yes.
        setResult(RESULT_CANCELED, answer)
        val store = WidgetStore(this)
        AlertDialog
            .Builder(this, R.style.WidgetDialog)
            .setTitle(R.string.widget_theme)
            .setSingleChoiceItems(R.array.widget_themes, store.theme(appWidgetId).ordinal) { dialog, index ->
                store.saveTheme(appWidgetId, WidgetTheme.entries[index])
                redrawWidget(this, appWidgetId)
                setResult(RESULT_OK, answer)
                dialog.dismiss()
            }.setOnDismissListener { finish() }
            .show()
    }
}
