import 'dart:math';

import '../../core/models.dart';

/// Shuffle stable choice IDs once per session. Answers are scored by ID, so
/// their position never affects correctness or a restored saved answer.
Map<String, List<String>> randomizeOptionOrder(
  List<StudyQuestion> questions, {
  Random? random,
}) {
  final rng = random ?? Random();
  return {
    for (final q in questions)
      q.id: q.options.map((o) => o.id).toList()..shuffle(rng),
  };
}
