import 'dart:math' as math;

/// SM-2 interval calculation; quality is 0 (forgot) to 5 (effortless recall).
class ReviewSchedule {
  const ReviewSchedule({
    this.repetitions = 0,
    this.intervalDays = 0,
    this.ease = 2.5,
    required this.dueAt,
  });
  final int repetitions, intervalDays;
  final double ease;
  final DateTime dueAt;

  ReviewSchedule grade(int quality, DateTime now) {
    if (quality < 0 || quality > 5) {
      throw ArgumentError.value(quality, 'quality');
    }
    final newEase = math.max(
      1.3,
      ease + 0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02),
    );
    final newRepetitions = quality < 3 ? 0 : repetitions + 1;
    final newInterval =
        (quality < 3
                ? 1
                : repetitions == 0
                ? 1
                : repetitions == 1
                ? 6
                : math.max(1, (intervalDays * ease).round()))
            .clamp(1, 3650);
    return ReviewSchedule(
      repetitions: newRepetitions,
      intervalDays: newInterval,
      ease: newEase,
      dueAt: now.add(Duration(days: newInterval)),
    );
  }
}
