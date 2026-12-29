import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:nudge/core/notifications/notification_sync_provider.dart';
import 'package:nudge/core/pro/pro_provider.dart';
import 'package:nudge/core/pro/store.dart';

import 'fake_phone.dart';
import 'fake_server.dart';
import 'fake_store.dart';
import 'pump_account.dart';
import 'pump_today.dart' show loadDatabase;

void main() {
  testWidgets(
    'a payment made while our server is down is taken at the next start',
    (tester) async {
      fakePhone.plan = null;
      fakePhone.store.owned = [playPurchase()];
      final container = await pumpAccount(tester, isLoggedIn: true);
      fakeServer.answers['/purchases'] = Response('', 500);
      container.listen(storeProvider, (_, _) {});
      await loadDatabase(tester);
      // Not closed, so it is not lost, and Google Play keeps it for the next try.
      expect(fakePhone.store.completed, isEmpty);
      expect(container.read(isProProvider), isFalse);

      fakeServer.answers['/purchases'] = planAnswer(lifetimePro);
      container.invalidate(storeProvider);
      await loadDatabase(tester);

      expect(fakePhone.store.completed, hasLength(1));
      expect(container.read(isProProvider), isTrue);
    },
  );

  testWidgets(
    'a refund locks what is over the free limit, and deletes nothing',
    (tester) async {
      final container = await pumpAccount(tester, isLoggedIn: true);
      await addHabits(tester, ['a', 'b', 'c', 'd', 'e', 'f', 'g']);
      container.listen(notificationSyncProvider, (_, _) {});
      await loadDatabase(tester);

      fakeServer.answers[planPath] = planAnswer({
        ...lifetimePro,
        'status': 'revoked',
      });
      // As the app does at its start and on resume.
      container.read(entitlementProvider.notifier).refresh().ignore();
      await loadDatabase(tester);

      expect(container.read(isProProvider), isFalse);
      final locks = await tester.runAsync(
        accountDatabase.select(accountDatabase.itemLocks).get,
      );
      expect(locks!.where((lock) => lock.isLocked), hasLength(2));
      expect(await countItems(tester), 7);
    },
  );
}
