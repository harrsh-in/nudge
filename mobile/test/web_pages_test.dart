import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/app_name.dart';

// The pages of nudge.harrsh.com, and the store texts. The rules are in the memories `server`, `notifications` and `product`.
const _site = 'https://nudge.harrsh.com';

String _read(String path) => File('../$path').readAsStringSync();

void main() {
  final files = {
    for (final file in Directory('../web/public').listSync())
      if (file is File) file.uri.pathSegments.last: file,
  };
  // Line breaks and indents count as one space, as in a browser, so the layout of the source does not matter.
  final pages = {
    for (final MapEntry(key: name, value: file) in files.entries)
      if (name.endsWith('.html'))
        name: file.readAsStringSync().replaceAll(RegExp(r'\s+'), ' '),
  };
  final style = _read('web/public/style.css');
  // The file that nginx serves for [path], as its `try_files` rule does.
  String fileFor(String path) => switch (Uri.parse(path).path) {
    '' || '/' => 'index.html',
    final path when path.contains('.') => path.substring(1),
    final path => '${path.substring(1)}.html',
  };

  test('the pages have no script, form or cookie, and no inline style', () {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      expect(
        page,
        isNot(matches(RegExp(r'<(script|form|style|iframe)|\s(style|on\w+)='))),
        reason: name,
      );
    }
  });

  test('nothing is loaded from another site', () {
    for (final MapEntry(key: name, value: page) in pages.entries) {
      for (final match in RegExp(
        r'(?:src=|<link rel="(?:stylesheet|icon|apple-touch-icon)" href=)"([^"]+)"',
      ).allMatches(page)) {
        expect(match[1], startsWith('/'), reason: name);
      }
    }
    expect(style, isNot(matches(RegExp(r'url\(|@import'))));
  });

  test('every link to our own pages leads to one', () {
    final paths = [
      for (final page in pages.values)
        for (final match in RegExp(
          '(?:href|src|content)="(?:$_site)?(/[^"]*)"',
        ).allMatches(page))
          match[1]!,
    ];
    expect(paths, isNotEmpty);
    for (final path in paths) {
      expect(files, contains(fileFor(path)), reason: path);
    }
  });

  test('the pages the app opens exist', () {
    final paths = [
      for (final match in RegExp(
        r"_open\(messenger, '(/[^']*)'\)",
      ).allMatches(File('lib/core/site_pages.dart').readAsStringSync()))
        match[1]!,
    ];
    expect(paths, ['/privacy', '/refunds']);
    for (final path in paths) {
      expect(files, contains(fileFor(path)), reason: path);
    }
  });

  test('the pages have the accent and the name of the app', () {
    String css(String name) =>
        RegExp('--$name: #([0-9a-f]+);').firstMatch(style)![1]!;
    String hex(int color) => color.toRadixString(16).substring(2);
    expect(css('accent'), hex(AppColors.light.highlight.toARGB32()));
    // Written short in the style sheet.
    expect(css('on-accent'), 'fff');
    expect(hex(AppColors.light.onHighlight.toARGB32()), 'ffffff');

    for (final MapEntry(key: name, value: page) in pages.entries) {
      expect(
        RegExp('<title>([^<]*)</title>').firstMatch(page)?[1],
        endsWith(appName),
        reason: name,
      );
    }
  });

  test('each page has its own description and address, in the sitemap', () {
    // The page for a wrong address has neither.
    final shared = {...pages}..remove('404.html');
    List<String?> all(String tag) => [
      for (final page in shared.values)
        RegExp('$tag="([^"]+)"').firstMatch(page)?[1],
    ];
    final descriptions = all('property="og:description" content');
    final addresses = all('rel="canonical" href');
    expect([...descriptions, ...addresses], everyElement(isNotNull));
    expect(descriptions.toSet(), hasLength(shared.length));
    expect(all('property="og:url" content'), addresses);
    expect(
      RegExp('<loc>([^<]+)</loc>')
          .allMatches(_read('web/public/sitemap.xml'))
          .map((match) => match[1]),
      unorderedEquals(addresses),
    );
    expect(
      _read('web/public/robots.txt'),
      contains('Sitemap: $_site/sitemap.xml'),
    );
  });

  test('the refund page says the time limit, and that renewal stops', () {
    final page = pages['refunds.html'];
    expect(page, contains('Within 48 hours of a payment'));
    expect(page, contains('charged twice'));
    expect(page, contains('we also stop its renewal'));
  });

  test('the privacy page says what is deleted when, and the age', () {
    final page = pages['privacy.html'];
    expect(page, contains('deleted 48 hours after sign-up'));
    expect(page, contains('up to 30 more days'));
    expect(page, contains('aged 16 and older'));
    // The plugin of the reminders keeps their titles unencrypted, so the page says so.
    expect(page, contains('keeps the titles'));
  });

  test('the store texts and the README never say the data is encrypted', () {
    for (final path in [
      'README.md',
      'docs/play-store/listing.md',
      for (final file in Directory(
        '../docs/play-store/release-notes',
      ).listSync())
        file.path.substring('../'.length),
    ]) {
      expect(
        _read(path).toLowerCase(),
        isNot(contains('encrypt')),
        reason: path,
      );
    }
  });
}
