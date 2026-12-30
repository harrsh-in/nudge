import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/day/day_item.dart';
import 'package:nudge/core/layout.dart';
import 'package:nudge/features/today/day_row.dart';

// The rows of one day in the order of [sortDay], with a hairline between them. A row that is added grows in and one that is deleted shrinks away, so the rows below it glide. A row that moves does both, a ticked one only after [tickedRowDuration]. A sliver.
class DayRows extends StatefulWidget {
  const DayRows({required this.items, required this.rowBuilder, super.key});

  // In Home order.
  final List<DayItem> items;
  final Widget Function(DayItem dayItem) rowBuilder;

  @override
  State<DayRows> createState() => _DayRowsState();
}

class _DayRowsState extends State<DayRows> {
  final _listKey = GlobalKey<SliverAnimatedListState>();

  // What the list shows now.
  late final _shown = sortDay(widget.items);
  // The rows ticked a moment ago, which have not moved yet.
  final _held = <String>{};
  Timer? _release;

  @override
  void didUpdateWidget(DayRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasOpen = {
      for (final DayItem(:item, :isFinished) in oldWidget.items)
        if (!isFinished) item.actionId,
    };
    final ticked = [
      for (final DayItem(:item, :isFinished) in widget.items)
        if (isFinished && wasOpen.contains(item.actionId)) item.actionId,
    ];
    if (ticked.isNotEmpty) {
      _held.addAll(ticked);
      // Each tick starts the wait again, so the list does not move under a finger that ticks several rows.
      _release?.cancel();
      _release = Timer(tickedRowDuration, () {
        _held.clear();
        setState(_showItems);
      });
    }
    _showItems();
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  // Changes what the list shows, step by step, into the items of now.
  void _showItems() {
    final newItems = sortDay(widget.items, held: _held);
    final newIds = {for (final DayItem(:item) in newItems) item.actionId};
    void remove(int index) {
      final dayItem = _shown.removeAt(index);
      _listKey.currentState?.removeItem(
        index,
        (_, animation) => IgnorePointer(
          child: DayRow(
            index: index,
            animation: animation,
            curve: motionCurve.flipped,
            child: widget.rowBuilder(dayItem),
          ),
        ),
        duration: slideDuration,
      );
    }

    // From the end, so a removal does not move the rows still to be checked.
    for (var index = _shown.length - 1; index >= 0; index--) {
      if (!newIds.contains(_shown[index].item.actionId)) remove(index);
    }
    for (final (index, dayItem) in newItems.indexed) {
      bool isSame(DayItem other) =>
          other.item.actionId == dayItem.item.actionId;
      bool isAt(int place) => place < _shown.length && isSame(_shown[place]);
      if (isAt(index)) continue;
      // The row here moved down, and is added again at its new place.
      if (isAt(index + 1)) {
        remove(index);
        continue;
      }
      final oldIndex = _shown.indexWhere(isSame);
      if (oldIndex >= 0) remove(oldIndex);
      _shown.insert(index, dayItem);
      _listKey.currentState?.insertItem(index, duration: slideDuration);
    }
    // The rows that stayed still hold what they showed before.
    _shown.setAll(0, newItems);
  }

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.only(top: space8, bottom: addButtonRoom),
    sliver: SliverAnimatedList(
      key: _listKey,
      initialItemCount: _shown.length,
      itemBuilder: (_, index, animation) => DayRow(
        index: index,
        animation: animation,
        curve: motionCurve,
        child: widget.rowBuilder(_shown[index]),
      ),
    ),
  );
}
