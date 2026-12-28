import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/tell.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/widgets/divided_row.dart';
import 'package:nudge/core/widgets/hairline.dart';
import 'package:nudge/core/widgets/quiet_button.dart';
import 'package:nudge/core/widgets/surface_card.dart';

// The backup codes in two columns between hairlines, or one for large text, with the button that copies them.
class BackupCodeGrid extends StatelessWidget {
  const BackupCodeGrid(this.codes, {this.onCopied, super.key});

  final List<String> codes;
  final VoidCallback? onCopied;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: codes.join('\n')));
    if (!context.mounted) return;
    onCopied?.call();
    tell(messenger, 'Backup codes copied');
  }

  @override
  Widget build(BuildContext context) {
    // By the text size, as a page of the account cannot measure its width.
    final columns = MediaQuery.textScalerOf(context).scale(10) > 13 ? 1 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var start = 0; start < codes.length; start += columns) ...[
                if (start > 0) const Hairline(),
                DividedRow([
                  for (final code in codes.sublist(
                    start,
                    min(start + columns, codes.length),
                  ))
                    Padding(
                      padding: const EdgeInsets.all(space14),
                      child: Text(
                        code,
                        textAlign: TextAlign.center,
                        style: headingStyle.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ]),
              ],
            ],
          ),
        ),
        const SizedBox(height: space12),
        QuietButton('Copy codes', onPressed: () => _copy(context)),
      ],
    );
  }
}
