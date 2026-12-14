import 'dart:math';

import 'jpt_models.dart';

/// Shuffle each level's pools independently, then repeat 3 normal + 1 special,
/// 4 normal + 1 special. Media paths, rather than type labels, identify specials.
List<JptQuestion> buildJptSequence(
  List<JptQuestion> questions, {
  required String level,
  Random? random,
}) {
  JptConfig.validateLevel(level);
  final eligible = questions
      .where((question) => question.level == level && question.isActive)
      .toList();
  validateJptQuestions(eligible, level: level);
  final rng = random ?? Random();
  final normal =
      eligible.where((question) => !question.hasImageAndAudio).toList()
        ..shuffle(rng);
  final special =
      eligible.where((question) => question.hasImageAndAudio).toList()
        ..shuffle(rng);
  final sequence = <JptQuestion>[];
  var normalIndex = 0;
  var specialIndex = 0;
  var spacingIndex = 0;
  while (normalIndex < normal.length && specialIndex < special.length) {
    final normalCount = JptConfig.normalSpacing[spacingIndex];
    for (
      var index = 0;
      index < normalCount && normalIndex < normal.length;
      index++
    ) {
      sequence.add(normal[normalIndex++]);
    }
    sequence.add(special[specialIndex++]);
    spacingIndex = (spacingIndex + 1) % JptConfig.normalSpacing.length;
  }
  sequence.addAll(normal.skip(normalIndex));
  sequence.addAll(special.skip(specialIndex));
  return List<JptQuestion>.unmodifiable(sequence);
}
