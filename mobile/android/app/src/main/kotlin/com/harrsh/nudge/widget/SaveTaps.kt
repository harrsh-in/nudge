package com.harrsh.nudge.widget

import android.content.Context
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import dev.fluttercommunity.workmanager.BackgroundWorker
import java.util.concurrent.TimeUnit

// Runs the background task of the app (lib/core/sync/sync_in_background.dart), which saves the taps, gives the widget its new list, plans the reminders again and syncs. WorkManager keeps it through a restart and tries again when it fails. The wait is how long a tapped row stays in its place, with the second the task takes (user choice). It also makes one run of several fast taps, and a newer tap replaces the run, which loses nothing as a tap is saved only once.
fun saveTapsInBackground(
    context: Context,
    waitSeconds: Long = 3,
) = enqueue(context, "widget_taps", ExistingWorkPolicy.REPLACE, waitSeconds, TimeUnit.SECONDS)

// WorkManager turns one of its receivers on when work is queued and off when none is left. Each time Android says the app changed, and the launcher builds its widgets again from blank: a white flash about a second after a tap. One task that is not due for years keeps the receiver on.
fun keepWidgetsSteady(context: Context) = enqueue(context, "widget_steady", ExistingWorkPolicy.KEEP, 3650, TimeUnit.DAYS)

private fun enqueue(
    context: Context,
    name: String,
    policy: ExistingWorkPolicy,
    delay: Long,
    unit: TimeUnit,
) {
    val request =
        OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setInputData(workDataOf(BackgroundWorker.DART_TASK_KEY to name))
            .setInitialDelay(delay, unit)
            .build()
    WorkManager.getInstance(context).enqueueUniqueWork(name, policy, request)
}
