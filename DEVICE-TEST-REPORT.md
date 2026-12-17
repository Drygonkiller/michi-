# Michi Japanese answer-option fix

Verified December 17, 2026 (Asia/Tokyo). Version 1.0.8+13 → 1.0.9+14.

## Changes and source locations

The previous option rendering replaced English-only choices with the question word or Japanese placeholder labels after grading. That behavior has been removed.

- lib/features/exam_bank/bank_question_text.dart, line 79, validates and returns the real Japanese option. Invalid or empty options raise a format error.
- lib/features/exam_bank/exam_bank_quiz.dart, lines 533 and 583, renders the same real option before and after grading. Placeholder fallback text and substitution of the question word were removed.
- lib/features/exam_bank/exam_bank_quiz.dart, line 441, renders the Japanese explanation as plain text instead of another option-like card.
- lib/features/exam_bank/bank_question_text.dart, line 28, adds the meaning-to-kanji prompt with a small English hint.
- lib/core/content_bank.dart reads only the Japanese sentence from a listening pair. The source listening JSON and all MP3 files are unchanged.

## Data verification

Every course has 500 vocabulary questions, consisting of 250 meaning_to_word, 125 reading and 125 example_sentence. There are zero word_to_meaning questions.

| Course | meaning_to_kanji | onyomi | kunyomi | word_using_kanji | reading_in_word | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| N5 | 84 | 84 | 82 | 83 | 167 | 500 |
| N4 | 131 | 169 | 100 | 50 | 50 | 500 |
| N3 | 290 | 60 | 50 | 50 | 50 | 500 |
| N2 | 300 | 50 | 50 | 50 | 50 | 500 |
| N1 | 150 | 150 | 100 | 50 | 50 | 500 |
| JFT-Basic | 130 | 170 | 100 | 50 | 50 | 500 |
| SSW | 100 | 100 | 100 | 100 | 100 | 500 |
| JPT | 150 | 150 | 100 | 50 | 50 | 500 |

All 8,000 vocabulary and kanji question IDs, correct-answer positions and source explanations were preserved. The flipped questions use the original English correct answer as the new stem hint and the original Japanese word or kanji as the correct option. Distractors come from that course's existing Japanese vocabulary or kanji set. Available same-level OpenJLPT parts of speech are used to prioritize vocabulary distractors, with a word-ending heuristic for original content.

All questions have four distinct nonempty Japanese options and answer positions distributed across 0–3. No repeated stem plus option set was found within a bank. All other vocabulary and kanji formats were unchanged. Each course still has 250 listening questions, and the collection retains 10,000 questions and 2,000 recordings.

## Automated checks

Flutter analysis is clean. All 290 tests passed. Coverage includes all banks' format counts and Japanese choices, rejection of invalid options, the reported JPT jpt-vocab-057 regression, listening choices during loading/errors/retry, answer locking and scoring, Japanese-only feedback and unchanged result behavior. Earlier tests expecting English options and placeholders were updated for the explicitly replaced option-language rule.

## Galaxy A25 touch checks

The test phone was Samsung Galaxy A25 (SM-A253C), Android 16/API 36. The existing isolated Michi Preview was launched with flutter run and verified as version 1.0.9+14. Its checked source matched the production Dart source and content.

| Phone check | Result |
| --- | --- |
| Launch | Pass |
| JPT jpt-vocab-057, 遠い | Pass. Exactly four real Japanese choices before answering and after a wrong selection. No placeholders or fifth option card. |
| Wrong-answer feedback | Pass. Selected option red, correct option green, real Japanese texts retained, no English in the answer screen. |
| N3 jlpt-n3-vocab-089, 暗記 | Pass. Choices are Japanese words. |
| Listening | Pass. Four Japanese sentences with no English option meanings. |
| Kanji meaning_to_kanji | Pass. English meaning hint with four kanji choices. |
| English stem hints | Small and muted. Japanese text retains the normal size. |
| Results | Existing result labels and scoring retained. |

The exact reported question IDs were selected from the real bundled quizzes through the local Dart debugger, then displayed and answered through phone touch. Random question ordering means the reported JPT item appeared as question 1 during this targeted check, rather than the previous screenshot's question 6.

Screenshots are retained locally in the sibling michi-options-2026-12-17 folder:
jpt-057-before.png, jpt-057-wrong.png, n3-anki-vocabulary.png, n3-listening-japanese.png and n3-meaning-to-kanji.png.

A bookmark-save warning appeared while using bookmark touches to repaint debugger-selected questions. This phone symptom was recorded; it was outside the requested answer-option checks. Automated bookmark and persistence tests passed. Initial debugger attachment was redirected through an existing Flutter debugging service; the final targeted checks used that service directly.

No release APK or app bundle was built or exported. Flutter run used temporary debug installers internally; those temporary installer files were removed after the phone test.
