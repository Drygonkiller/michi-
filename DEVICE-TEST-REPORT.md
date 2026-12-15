# Michi device test report

Tested on December 15, 2026 (Asia/Tokyo). The project moved from `1.0.6+11` to `1.0.7+12`.

| Check | Result |
| --- | --- |
| Phone | Samsung Galaxy A25 (SM-A253C), Android 16 (API 36), connected over USB |
| Launch | Pass. `flutter run` launched the final source on the phone. Home rendered and responded to touch. |
| Installation scope | The existing Michi Preview was updated in place. The Google Play installation of `app.michiprep.michi` retained its version and installation metadata. The checked-in production identity is unchanged. |
| Flutter analysis | Clean |
| Flutter test suite | 281 passed, including the existing tests and new bank, offline, Home and quiz tests. |
| App artifacts | Direct debug installation only. Temporary debug installers were removed after testing. No release APK or app bundle was built or exported. |

## Phone checks

| Step | Result |
| --- | --- |
| Home and JLPT N5 | Pass. Home and Profile were the two tabs. The N5 chip opened the three section cards. |
| Vocabulary | Pass. One correct answer showed a green check. A wrong answer showed a red cross on the selection and a green check on the correct answer. Options locked and the quiz waited for Next or Finish. |
| Results | Pass. After two answers the result showed 1 of 2 and 50%, with Play again and Back to sections. |
| Listening | Pass. Four Japanese and English pairs were visible before playback. Touching Play, Pause and Resume changed the control state as expected. The phone playback capture contained a non-silent signal. Answering stopped playback and locked the options. |
| Download and offline replay | Pass. Listening changed to Downloaded. After Wi-Fi and mobile data were temporarily disabled, Android reported no active network. The downloaded N5 Listening quiz reopened, played a recording and accepted an answer. Both radio settings were restored. |
| Profile | Pass. The progress card showed Level 1, 176 total XP and 24 XP to the next level. The stat cards showed 23 questions, 61% accuracy, 5 study minutes and a one-day streak. |
| Home banner | Pass for Google's sample banner. Home displayed the Test Ad label and logged a loaded callback and an impression. The section and quiz screens had no banner. |

The phone test used the Preview guest profile. Live Google/email sign-in, live progress sync and production ad delivery were outside this phone session. The existing auth flow and progress storage were exercised in the Flutter suite. The one-day streak currently displays the plural label “1 days.” Flutter's Android build logged an existing plugin compatibility warning. No unhandled startup error appeared in the final Preview log.

## Bundled content

JLPT N5, N4, N3, N2 and N1, JFT-Basic, SSW and JPT are all present. Each has 500 vocabulary, 500 kanji and 250 listening questions with 250 MP3s. That is 10,000 questions and 2,000 recordings. Every section and audio path was validated in the Flutter suite. The phone interaction covered the N5 flow.

The Part A archive contained 9,000 question rows and 1,750 MP3s. It updated N5 Listening and added the other seven courses in commit [0757662](https://github.com/Drygonkiller/michi-/commit/075766295953301af4c21a29e4d276b8e4e64eb3). JPT contains original Michi practice. Firebase remains available for the existing account and progress sync. The bundled bank supplies questions and recordings.
