# Michi device test report

Verified December 16, 2026 (Asia/Tokyo). Version 1.0.7+12 → 1.0.8+13.

The question screen displays Japanese normally and English at 65% size in muted gray. After answering, question text, options, explanation, feedback marks, controls and accessibility labels display Japanese only. Results retain their existing labels.

| Bank | Meaning before → after | Onyomi | Kunyomi | Word use | Word reading | Kanji coverage |
| --- | --- | --- | --- | --- | --- | --- |
| N1 | 200 → 150 | 150 → 150 | 100 → 100 | 25 → 50 | 25 → 50 | 500 → 500 |
| N2 | 398 → 300 | 50 → 50 | 30 → 50 | 11 → 50 | 11 → 50 | 398 → 398 |
| N3 | 387 → 290 | 60 → 60 | 30 → 50 | 12 → 50 | 11 → 50 | 387 → 387 |
| N4 | 169 → 131 | 169 → 169 | 100 → 100 | 31 → 50 | 31 → 50 | 169 → 169 |
| JFT-Basic | 170 → 130 | 170 → 170 | 100 → 100 | 30 → 50 | 30 → 50 | 200 → 200 |

All five banks contain 500 questions, four distinct choices each, distinct questions, and 125 correct answers in each option position. Retained questions preserve their IDs and contents. New JFT questions use OpenJLPT with updated attribution alongside retained original Michi questions.

Part A was pushed as a89f3734b864d68944ef59837e9f116b5b624938.

## Galaxy A25 checks

The connected Samsung SM-A253C runs Android 16 (API 36). The isolated Michi Preview was launched using flutter run.

| Check | Result |
| --- | --- |
| Launch | Passed |
| Vocabulary small English options | Passed, screenshot captured |
| Listening normal Japanese with small English below | Passed, screenshot captured |
| Wrong answer and correct answer feedback with Japanese only | Passed, including accessibility labels |
| Result screen | Passed, existing labels retained |
| N2 kunyomi, word use and word reading | All observed, screenshots captured |
| N3 kunyomi, word use and word reading | All observed, screenshots captured |

Screenshots are retained locally in the sibling michi-bilingual-2026-12-16 folder. Only practice content and the phone status bar are present in those images.

Flutter analysis passed. The first corrected suite passed 287 tests. A later full rerun encountered a 30-second SQLite reopening timeout under concurrent Android compilation; the final reduced-concurrency rerun is recorded below.

During testing the progress accessibility value assertion and a Back icon English accessibility label were corrected. Android reported existing Kotlin plugin compatibility warnings. Testing used the guest Preview profile.

No release APK or app bundle was built. Flutter run uses temporary debug installation files internally.
Final rerun passed all 287 tests with concurrency set to two. Final Flutter analysis was clean.

## Follow-up bug fixes

The quiz now pauses its timers when the application becomes inactive, hidden or paused, and while a study note is open. Result duration uses active study time. Next and Finish also wait for the answer-saving operation to complete. English-only distractors display Japanese status labels after grading instead of empty option cards. The one-day Profile label uses “1 day.”

Flutter analysis was clean for these changes. The updated Preview was launched using flutter run on the Galaxy A25. The vocabulary small-English display, bilingual listening, Japanese-only wrong-answer feedback and result labels were verified again through touch. The background timer has an additional regression test.
Final follow-up verification passed all 288 tests, including the background timer regression.
