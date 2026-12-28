import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/app_icons.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/text_styles.dart';
import 'package:nudge/core/widgets/fade_on_change.dart';
import 'package:nudge/core/widgets/hairline.dart';
import 'package:nudge/core/widgets/tappable.dart';

// Shown in place of a value that is missing.
const notSetLabel = 'Not set';

class FieldRow extends StatelessWidget {
  const FieldRow({
    required this.label,
    this.icon,
    this.value,
    this.valueColor,
    this.trailing,
    this.onTap,
    this.onClear,
    this.deleteLabel,
    this.inset = sidePadding,
    this.enabled = true,
    super.key,
  });

  final String label;
  final IconData? icon;
  final String? value;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  // Set when [onClear] deletes the row for good: it says what, and a trash icon stands in place of the cross.
  final String? deleteLabel;
  // Space at both sides. 0 on a page that has its own padding.
  final double inset;
  // False greys the row out and takes no tap. A row that only has no [onTap] keeps its colors.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canClear = value != null && onClear != null;
    final textColor = enabled ? colors.text : colors.faint;
    return Tappable(
      onTap: switch (onTap) {
        final tap? when enabled => () {
          FocusManager.instance.primaryFocus?.unfocus();
          tap();
        },
        _ => null,
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: rowHeight),
        padding: EdgeInsets.only(left: inset, right: canClear ? 0 : inset),
        decoration: BoxDecoration(border: Border(bottom: hairlineSide(colors))),
        child: Row(
          children: [
            Expanded(
              child: Row(
                spacing: rowGap,
                children: [
                  if (icon != null)
                    Icon(icon, size: rowIconSize, color: textColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: space4),
                      // A value that does not fit beside the label goes under it, so large text is never cut.
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: rowGap,
                        children: [
                          Text(
                            label,
                            style: rowStyle.copyWith(color: textColor),
                          ),
                          if (trailing == null || value != null)
                            FadeOnChange(
                              value: value,
                              child: Text(
                                value ?? notSetLabel,
                                style: rowStyle.copyWith(
                                  color: value == null
                                      ? colors.muted
                                      : valueColor ?? textColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            if (canClear)
              Semantics(
                button: true,
                label: deleteLabel ?? 'Clear',
                child: Tappable(
                  onTap: onClear,
                  // The gap before the cross and the side padding after it take taps too.
                  child: Container(
                    width: tapTargetSize,
                    height: tapTargetSize,
                    alignment: Alignment.centerRight,
                    padding: EdgeInsets.only(right: inset),
                    child: Icon(
                      deleteLabel == null ? Icons.close : deleteIcon,
                      size: deleteLabel == null ? 16 : rowIconSize,
                      color: deleteLabel == null ? colors.text : colors.failed,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
