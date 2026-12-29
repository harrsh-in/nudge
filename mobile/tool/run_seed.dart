import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/database.dart';

// Runs [seed] inside the app, as only the app can read the database key. The script that started it waits for the "Seed done" or "Seed failed" line (`seed_app` in scripts/local-api.sh).
Future<void> runSeed(Future<int> Function(AppDatabase database) seed) async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = AppDatabase();
  try {
    final added = await database.transaction(() => seed(database));
    debugPrint('Seed done: $added added');
  } on Object catch (error) {
    debugPrint('Seed failed: $error');
  } finally {
    await database.close();
  }
}
