import 'package:nudge/core/database.dart';
import 'package:nudge/core/notifications/sync_notifications.dart';
import 'package:nudge/core/usage_data/collection.dart';
import 'package:nudge/core/widget/sync_widget.dart';

// Brings what the phone shows outside the app in step with the database: the widget, then the notifications, as its taps can mark an item done.
Future<void> syncPhone(AppDatabase database) async {
  try {
    await syncWidget(database);
  } on Object catch (error, stack) {
    // The reminders are planned also when the widget fails.
    reportError(error, stack);
  }
  await syncNotifications(database);
}
