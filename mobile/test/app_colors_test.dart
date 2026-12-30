import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';

import 'contrast.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('every ${brightness.name} color can be read where it is used', () {
      final colors = AppColors.of(brightness);
      final AppColors(:background, :surface, :subtle, :highlightSoft) = colors;
      void expectRatio(double ratio, List<Color> inks, List<Color> fills) {
        for (final ink in inks) {
          for (final fill in fills) {
            expect(
              contrast(ink, fill),
              greaterThanOrEqualTo(ratio),
              reason: '$ink on $fill',
            );
          }
        }
      }

      final soft = [
        (colors.done, colors.doneSoft),
        (colors.failed, colors.failedSoft),
        (colors.pending, colors.pendingSoft),
        (colors.skipped, colors.skippedSoft),
        (colors.orange, colors.orangeSoft),
      ];
      // Text: 4.5:1.
      expectRatio(
        4.5,
        [colors.text, colors.muted, colors.faint],
        [background, surface, subtle],
      );
      expectRatio(4.5, [colors.text, colors.muted], [highlightSoft]);
      expectRatio(4.5, [colors.onHighlight], [colors.highlight]);
      // The Stop button of an alarm has very large text.
      expectRatio(3, [colors.onHighlight], [colors.failedSolid]);
      for (final (color, fill) in soft) {
        expectRatio(4.5, [color], [background, surface, fill]);
        expectRatio(4.5, [colors.text], [fill]);
      }
      // Outlines and shapes: 3:1.
      expectRatio(
        3,
        [
          colors.highlight,
          colors.border,
          colors.doneSolid,
          colors.failedSolid,
          colors.pendingSolid,
          colors.skippedSolid,
        ],
        [background, surface],
      );
      expectRatio(3, [colors.highlight], [highlightSoft]);
    });

    test('the widget has a true copy of the ${brightness.name} colors', () {
      final colors = AppColors.of(brightness);
      final palette =
          RegExp(
            'val ${brightness.name}Palette =\\s*Palette\\((.*?)\\)',
            dotAll: true,
          ).firstMatch(
            File(
              'android/app/src/main/kotlin/com/harrsh/nudge/widget/WidgetColors.kt',
            ).readAsStringSync(),
          )?[1];
      final copies = {
        for (final match in RegExp(
          r'(\w+) = 0x([0-9A-F]{8})',
        ).allMatches(palette ?? ''))
          match[1]: int.parse(match[2] ?? '', radix: 16),
      };
      expect(copies, {
        for (final MapEntry(key: name, value: color) in {
          'surface': colors.surface,
          'subtle': colors.subtle,
          'border': colors.border,
          'text': colors.text,
          'muted': colors.muted,
          'done': colors.done,
          'doneSoft': colors.doneSoft,
          'failed': colors.failed,
          'failedSoft': colors.failedSoft,
          'pending': colors.pending,
          'pendingSoft': colors.pendingSoft,
          'skipped': colors.skipped,
          'skippedSoft': colors.skippedSoft,
          'orange': colors.orange,
          'orangeSoft': colors.orangeSoft,
          'highlight': colors.highlight,
          'onHighlight': colors.onHighlight,
          'highlightSoft': colors.highlightSoft,
        }.entries)
          name: color.toARGB32(),
      });
    });

    test(
      'the widget theme screen has the ${brightness.name} accent and surface',
      () {
        final colors = AppColors.of(brightness);
        final folder = brightness == Brightness.light
            ? 'values'
            : 'values-night';
        final style = File('android/app/src/main/res/$folder/widget_styles.xml')
            .readAsStringSync();
        for (final (item, color) in [
          ('colorAccent', colors.highlight),
          ('colorBackgroundFloating', colors.surface),
        ]) {
          final hex = color.toARGB32().toRadixString(16).toUpperCase();
          expect(style, contains('android:$item">#$hex<'));
        }
      },
    );
  }
}
