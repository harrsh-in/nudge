import 'dart:ui';

import 'package:nudge/core/database.dart';
import 'package:nudge/core/sync_phone.dart';

// Where the open app listens for a change made here.
const databaseChangedPort = 'database_changed';

// For work outside the app, such as a tap on a notification: runs [write], brings the widget and the notifications in step and closes [database]. Then it tells the open app, if any, to read again.
Future<void> writeInBackground(
  AppDatabase database,
  Future<void> Function() write,
) async {
  try {
    await write();
    await syncPhone(database);
  } finally {
    await database.close();
    // Also after a failure: the write can be saved although the plan is not.
    IsolateNameServer.lookupPortByName(databaseChangedPort)?.send(null);
  }
}
