import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/internet.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/core/widgets/field_row.dart';

// A row that opens something, with [end] to show what: another app, or a screen of this one.
class LinkRow extends StatelessWidget {
  const LinkRow({
    required this.label,
    required this.icon,
    required this.onTap,
    this.end = Icons.open_in_new,
    this.endSize = smallIconSize,
    this.offline = false,
    this.value,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final IconData end;
  final double endSize;
  // Greyed out, with that there is no internet in place of [end].
  final bool offline;
  // What it is set to, before [end].
  final String? value;

  @override
  Widget build(BuildContext context) => FieldRow(
    label: label,
    icon: icon,
    inset: 0,
    value: offline ? noInternetLabel : value,
    valueColor: offline ? context.colors.failed : context.colors.muted,
    trailing: offline
        ? null
        : Icon(end, size: endSize, color: context.colors.muted),
    onTap: onTap,
    enabled: !offline,
  );
}
