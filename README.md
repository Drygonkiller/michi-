# Michi · Japan Prep

A native Flutter application for independent JLPT N5–N1, JPT, JFT-Basic and SSW preparation. Android, iOS and web share the Dart application; the mobile projects are native Flutter apps.

## Study tracks and JPT practice

Learners can switch tracks during practice. JLPT, JFT-Basic and SSW sessions retain their place and answers. JPT retains answered progress and begins a new quiz after leaving. The question library includes downloadable sets. JPT has a separate N1–N5 picker, mixed text and listening questions, and level-specific scoring.

The live JPT bank contains original exercises. Third-party source recordings and test documents stay outside the app and this repository.

## Reliability and banner recovery (version `1.0.3+8`)

Version **`1.0.3+8`** fixes duplicate practice starts, repeated flashcard grading, stale search results, interrupted online-library loading, slow preference saves and stalled banner loading. Study-track counts now use an aggregate query and remain cached until the library changes. Advertising recovery stays bounded and follows Google's current consent decision. See [quality fixes](docs/QUALITY_FIXES.md) for the changes and verification scope.

The complete version 8 Flutter suite passed **178/178** on November 3, with a separate targeted run passing **37/37**. Flutter analysis passed with no issues. The signed **`1.0.3+8`** bundle passed structural, signature, native-alignment, private-value and startup-constructor checks. A separate registered-test-device debug APK passed two cold starts on **Samsung SM-A253C, Android 16/API 36**, with the supplied banner visibly marked **Test Ad** and SDK loaded/impression callbacks. Practice and Search hid the banner, and reconnect restored Home automatically. Existing account and saved-session data remained intact. See [quality verification](docs/android-quality-verification.json) and [sanitized phone results](docs/android-quality-device.json).

The phone check used a debug QA APK; it does not establish production AAB installation, Play Integrity or live monetization. AdMob's last read-only status observation, on **November 2, 2026**, was **Requires review**; approval and publisher privacy-message setup remain pending for public monetization.

Historical release bundles and phone verification receipts are kept locally.

## Nepali language improvements (version `1.0.2+7`)

Version **`1.0.2+7`** makes **नेपाली** selectable on the first onboarding screen and fills missing Nepali controls across Home, practice, flashcards, question navigation, answer feedback, results and account notices. Existing learners can choose **Profile → Settings & language → App language → नेपाली**. The separate explanation language follows the interface until explicitly selected. Japanese exam prompts and answer options stay in Japanese, and authored English lesson bodies are unchanged. See [Nepali language support](docs/NEPALI_LANGUAGE.md) for scope and verification.

## Android startup crash fix (version `1.0.1+6`)

Version **`1.0.1+6`** fixes the release startup crash reported by Google Play. The release optimizer had removed the constructor Room needs to create WorkManager's database before Flutter starts. An explicit AndroidX keep rule preserves that constructor, and a compiled-artifact verifier guards against recurrence. The signed replacement AAB passes bundle/signature checks and three cold launches of its generated APKs on the Android 7.0/API 24 emulator. See [the startup fix](docs/ANDROID_STARTUP_FIX.md), [verification](docs/android-startup-fix-verification.json) and [bundle handoff](docs/ANDROID_APP_BUNDLE.md). It has not been uploaded to Google Play.

## Home banner ads (version `1.0.0+5`)

Version **`1.0.0+5`** adds an Android Home banner for the supplied AdMob app and banner unit. Ad requests wait for Google's UMP privacy check; privacy options are available when required. Debug builds use Google's sample banner unless the owner's unit is explicitly enabled with a valid test-device configuration. Release builds use the supplied unit. iOS, web and desktop ads are disabled. Device results and the distinction between sample ads, own-unit testing and live monetization are recorded in [ADMOB_SETUP.md](docs/ADMOB_SETUP.md).

On Samsung, both Google's sample banner and the supplied banner unit rendered with **Test Ad** labels and produced loaded/impression callbacks. The Home banner disappeared on Practice, and the existing saved-session Resume card remained untouched. Analysis for version +5 found no issues and its full Flutter suite passed **115/115**. The supplied-unit result uses a registered test device; **live ads and revenue are not verified**. The last AdMob inspection showed **Requires review**, and UMP reported missing privacy forms despite allowing requests on this phone. See the [advertising receipt](docs/android-admob-verification.json) for the tested scope and remaining publisher setup.

## Internet-required library (version `1.0.0+4`)

Updated **2026-10-15, Asia/Tokyo**. Version **`1.0.0+4`** requires internet and adds **200 original questions**, taking the collection from **100 to 300**. Firestore **revision 2** is published, and all nine pages passed anonymous server readback/checksums. That version's APK built and installed on Samsung: its library showed **300**, the existing Google account and saved-session Resume card remained, running-app/offline-cold-start access was blocked, and reconnect restored Home automatically. Its full Flutter suite passed **87/87**, security-rule emulator tests **12/12**, and analysis found no issues. See [version +4 APK/device verification](docs/android-internet-required-verification.json), [publication](docs/online-library-publication.json) and [server verification](docs/online-library-server-verification.json).

The canonical `main` app now requires a fresh HTTPS connectivity check and a validated Firestore library before showing study screens. It opens an internet-required screen when access is unavailable; cached questions do not provide offline study. A lost network interface blocks access immediately. Wi-Fi without working internet is detected by a check every 15 seconds, with bounded request timeouts. Startup, resume and reconnect recheck the service. See [INTERNET_REQUIRED.md](docs/INTERNET_REQUIRED.md) for the exact behavior and verification status.

Questions and the study catalog come from a versioned Firestore library. Future reviewed pilot updates can be published without replacing the APK. **Question library → Refresh questions** requests the latest version. Compatible question additions can apply while a saved session exists, provided every active question remains exactly unchanged. Changed or missing active questions defer the update until the saved session finishes; saved answers and choice order are never rewritten. Local SQLite remains for integrity checks, account isolation, history and session persistence; it does not grant offline access. Existing study data is preserved by the update.

## Run and build

Use Flutter **3.47.5 / Dart 3.13.4** and the Android SDK, then run from this folder:

```powershell
flutter pub get
flutter devices
flutter run -d YOUR_ANDROID_DEVICE_ID
```

Set up the Android or iOS Firebase client file locally using [Firebase setup](FIREBASE_SETUP.md). Git excludes these files. A complete published online library and working project access are required to use the app.

For the direct-install Android debug pilot:

```powershell
flutter build apk --debug --target-platform android-arm64 --dart-define=FIREBASE_APP_CHECK_DEBUG=true
```

Register each test installation's App Check debug token privately. Tokens are not source configuration or transferable APK credentials. Release builds use production attestation:

```powershell
flutter build apk --release --no-tree-shake-icons
```

The icon flag avoids this Windows machine's blocked font-subset utility. Without `android/key.properties`, release builds use the local debug signing key for device QA; owner signing and production-provider verification are required for store release. Run tests and builds sequentially. iOS requires a Mac, Xcode, signing and a physical iPhone; no iOS build/device pass has been recorded. See [MOBILE_RELEASE.md](docs/MOBILE_RELEASE.md).

## Accounts and service scope

Users can tap **Sign in with Google** and choose their Gmail/Google account on the phone without creating a Michi password. Email/password remains available. The Oct 13 `1.0.0+3` Samsung pilot verified Google login, initial Firestore study preferences and staying signed in after cold reopen. Its **65/65** host-test result is historical evidence, not a result for the current change. See [GOOGLE_SIGN_IN.md](docs/GOOGLE_SIGN_IN.md) and [the receipt](docs/android-google-verification.json).

The owner selected free Firebase services. Authentication, Firestore and the deployed Hosting connectivity endpoint are used. **Billing is not linked; Storage and Cloud Functions are not deployed.** The new question library uses Firestore documents, so it does not require Storage or Functions. The optional Storage package publisher, trusted deletion, server rankings and announcement dispatch remain unavailable. `MICHI_ENABLE_CLOUD_FUNCTIONS` defaults to false. See [FIREBASE_SETUP.md](FIREBASE_SETUP.md) and [LIVE_ONLINE_STATUS.md](docs/LIVE_ONLINE_STATUS.md).

## Study features and content limits

Vocabulary and kanji data: OpenJLPT (<https://github.com/evanclan/OpenJLPT>), [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)

See the [OpenJLPT source notice](https://github.com/evanclan/OpenJLPT/blob/main/NOTICE.md) for credits to JMdict, KANJIDIC2, Jonathan Waller's JLPT lists and Tatoeba.

The [JLPT N5 question bank](content/jlpt/n5/) contains 500 vocabulary, 500 kanji, and 250 listening questions with MP3s. It is kept outside the app assets for a later import. The [N5 QA report](QA-REPORT.md#michi-jlpt-n5-question-qa) records the checks and review limits, and the [content credits](content/jlpt/n5/ATTRIBUTION.md) cover the dataset and listening voice.

The app includes onboarding and track selection; lessons, vocabulary, kanji, flashcards and search; configurable practice; shuffled choices with stable answer IDs; saved timed sessions and answer review; mistakes, bookmarks, notes, spaced review, goals and history; four interface/explanation languages and light/dark appearance. Google/Email accounts sync study data through Firestore. Full mocks remain blocked when required section counts or recorded listening content are missing.

The published general library contains **300 original pilot questions**, 22 lessons, 48 vocabulary cards, 20 kanji cards and references to original notice images. Server readback verified all question IDs and four explanation languages. Lesson bodies and card meanings remain English. The separate JPT bank contains original listening exercises. Independent educator, native-speaker and translation review remains required. See [CONTENT_REVIEW.md](docs/CONTENT_REVIEW.md).

## Verification and tooling

```powershell
flutter analyze
flutter test
dart run tools/validate_content.dart assets/content/starter.json
```

Record actual results in [QA_STATUS.md](docs/QA_STATUS.md). Guest integration fixtures use an explicitly local configuration to test persistence; they do not prove the production internet gate. Live sign-in fixtures must run on a QA installation, since native Authentication is shared by the installed application. Do not run logout/cleanup fixtures against a learner's real signed-in account.

[CONTENT_IMPORT_GUIDE.md](CONTENT_IMPORT_GUIDE.md) describes the optional full package workflow; [SECURITY.md](SECURITY.md) describes authorization. Michi is independent of the examination organizers and Japanese government. Important schedules and requirements must be checked against the official sources linked in the app.
