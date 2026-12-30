import 'package:nudge/core/dates.dart';
import 'package:nudge/core/habit_log.dart';

// "2 of 3 this week". "That week" for a [day] in another one than [now], which is today unless the text is made ahead of time.
String goalLabel(PeriodGoal goal, DateTime day, [DateTime? now]) {
  final (:done, :target, :period) = goal;
  final isNow = period.startOf(day) == period.startOf(now ?? today());
  return '$done of $target ${isNow ? 'this' : 'that'} ${period.unit}';
}
