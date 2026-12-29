import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_theme.dart';

// What has a shared widget (CLAUDE.md, "Reuse first"), and the only files that may build it, in order. A new file here needs the user's yes.
const _homes = {
  r'\bFilledButton(\.(icon|tonal|tonalIcon))?\(': [
    'core/widgets/main_button.dart',
    'features/account/submit_button.dart',
  ],
  r'\bTextButton(\.icon)?\(': [
    'core/widgets/bar_button.dart',
    'core/widgets/empty_state.dart',
    'core/widgets/quiet_button.dart',
    'features/account/page_switch.dart',
  ],
  r'\b(Elevated|Outlined)Button(\.icon)?\(': <String>[],
  r'\bIconButton(\.(filled|filledTonal|outlined))?\(': [
    'core/widgets/haptic_icon_button.dart',
  ],
  r'\bFloatingActionButton(\.(small|large|extended))?\(': [
    'core/widgets/add_button.dart',
  ],
  r'\bshowModalBottomSheet\b[<(]': ['core/widgets/show_app_sheet.dart'],
  // Colors, corners and depth: one home, or none at all.
  // A written-out color. One built from a hex field has more than the number inside the brackets.
  r'\bColor\(0x[0-9A-Fa-f]{8}\)|\bColor\.from(ARGB|RGBO)\(': [
    'core/app_colors.dart',
    'core/category_colors.dart',
  ],
  r'\bColors\.(?!transparent)': ['core/category_colors.dart'],
  r'\bRadius\.circular\(': ['core/layout.dart'],
  r'\b(InkWell|InkResponse|BoxShadow)\b': <String>[],
  r'\b\w*[eE]levation: [1-9]': <String>[],
};

void main() {
  test('no tap leaves a ripple, in either theme', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness);
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect((theme.splashColor.a, theme.highlightColor.a), (0, 0));
    }
  });

  test('buttons, sheets and the style rules have one home', () {
    final sources = {
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          file.path.substring('lib/'.length): file.readAsStringSync(),
    };

    expect({
      for (final pattern in _homes.keys)
        pattern: [
          for (final MapEntry(key: path, value: source) in sources.entries)
            if (source.contains(RegExp(pattern))) path,
        ]..sort(),
    }, _homes);
  });
}
