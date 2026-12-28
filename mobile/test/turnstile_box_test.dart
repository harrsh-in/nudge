import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/limits.dart';
import 'package:nudge/core/theme_mode.dart';
import 'package:nudge/features/account/turnstile_box.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_server.dart';
import 'pump_account.dart';
import 'pump_today.dart' show tapAndSettle;

Uri _page(Brightness brightness) => Uri.parse(
  'https://api-nudge.harrsh.com/turnstile?theme=${brightness.name}',
);
const _logInPath = '/sign-in/email';
final _box = find.byType(TurnstileBox);
final _failure = find.textContaining('Could not load the security check.');

void main() {
  // Sends a log in that the server wants a check for. The check waits for the test.
  Future<void> openCheckedLogIn(WidgetTester tester) async {
    fakeServer.checkedPaths.add(_logInPath);
    fakeWebView.answer = null;
    await openLogIn(tester);
    await submit(tester);
  }

  Future<void> pass(WidgetTester tester) async {
    fakeWebView.send('{"token":"passed"}');
    await tester.pumpAndSettle();
  }

  testWidgets('the check shows only when the server asks, then sends again', (
    tester,
  ) async {
    await pumpAccount(tester);
    await openLogIn(tester);
    expect(_box, findsNothing);
    expect(fakeWebView.opened, isEmpty);

    fakeServer.checkedPaths.add(_logInPath);
    fakeWebView.answer = null;
    await submit(tester);
    expect(_box, findsOneWidget);
    expect(submitButton, findsNothing);
    expect(fakeWebView.opened, [_page(Brightness.light)]);

    fakeServer.answers[_logInPath] = refusal('INVALID_EMAIL_OR_PASSWORD', 401);
    await pass(tester);
    expect(_box, findsNothing);
    expect(submitButton, findsOneWidget);
    expect(
      fakeServer.requests.map((sent) => sent.headers['x-captcha-response']),
      [null, 'passed'],
    );
  });

  testWidgets('a change of a field drops the request that waits', (
    tester,
  ) async {
    await pumpAccount(tester);
    await openCheckedLogIn(tester);
    await type(tester, field('Password'), '$testPassword-2');
    await tester.pumpAndSettle();
    expect(_box, findsNothing);
    expect(submitButton, findsOneWidget);
    // An answer of the box that is gone changes nothing.
    await pass(tester);
    expect(fakeServer.requests, hasLength(1));

    // Done on the keyboard asks for a new check.
    await tester.showKeyboard(field('Password'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_box, findsOneWidget);
    fakeServer.answers[_logInPath] = loggedInAnswer;
    await pass(tester);
    expect(fakeServer.requests, hasLength(3));
  });

  testWidgets('the check has the theme of the app', (tester) async {
    final container = await pumpAccount(tester);
    await container.read(themeModeProvider.notifier).select(ThemeMode.dark);
    await tester.pumpAndSettle();
    await openCheckedLogIn(tester);
    await container.read(themeModeProvider.notifier).select(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(fakeWebView.opened, [
      _page(Brightness.dark),
      _page(Brightness.light),
    ]);
  });

  testWidgets('only the page itself can open in the check', (tester) async {
    await pumpAccount(tester);
    await openCheckedLogIn(tester);
    for (final (isMainFrame, decision) in [
      (true, NavigationDecision.prevent),
      (false, NavigationDecision.navigate),
    ]) {
      expect(
        await fakeWebView.onNavigationRequest(
          NavigationRequest(
            url: 'https://example.com',
            isMainFrame: isMainFrame,
          ),
        ),
        decision,
      );
    }
  });

  void failLoad({required bool isForMainFrame}) =>
      fakeWebView.onWebResourceError(
        WebResourceError(
          errorCode: -2,
          description: '',
          isForMainFrame: isForMainFrame,
        ),
      );
  void failHttp(Uri address) => fakeWebView.onHttpError(
    HttpResponseError(request: WebResourceRequest(uri: address)),
  );

  for (final (name, fail) in [
    ('an error of Cloudflare', () => fakeWebView.send('{"error":"110200"}')),
    ('no internet', () => failLoad(isForMainFrame: true)),
    ('an error of the server', () => failHttp(_page(Brightness.light))),
  ]) {
    testWidgets('$name says so, and can be tried again', (tester) async {
      await pumpAccount(tester);
      await openCheckedLogIn(tester);
      // Parts of the page can fail while the check still works.
      failLoad(isForMainFrame: false);
      failHttp(Uri.parse('https://challenges.cloudflare.com'));
      await tester.pumpAndSettle();
      expect(_failure, findsNothing);

      fail();
      await tester.pumpAndSettle();
      expect(_failure, findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Log in'), findsNothing);

      await tester.ensureVisible(find.text('Try again'));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.text('Try again'));
      expect(_failure, findsNothing);
      await pass(tester);
      expect(submitButton, findsOneWidget);
      expect(fakeServer.requests, hasLength(2));
    });
  }

  testWidgets('a check that never loads fails, one that shows can wait', (
    tester,
  ) async {
    await pumpAccount(tester);
    await openCheckedLogIn(tester);
    expect(find.text('Security check ...'), findsOneWidget);
    fakeWebView.send('{"isReady":true}');
    await tester.pump(requestTimeout);
    await tester.pumpAndSettle();
    expect(_failure, findsNothing);

    await tapAndSettle(tester, find.byType(BackButton));
    await openCheckedLogIn(tester);
    await tester.pump(requestTimeout);
    await tester.pumpAndSettle();
    expect(_failure, findsOneWidget);
  });

  testWidgets('a late answer to a closed page changes nothing', (tester) async {
    await pumpAccount(tester);
    await openCheckedLogIn(tester);
    await tapAndSettle(tester, find.byType(BackButton));
    fakeWebView.send('{"token":"late"}');
    failLoad(isForMainFrame: true);
    await tester.pumpAndSettle();
    expect(fakeServer.requests, hasLength(1));
  });
}
