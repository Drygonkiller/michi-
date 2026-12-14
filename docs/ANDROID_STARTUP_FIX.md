# Android startup crash — version 1.0.1 (6)

Google Play reported that version 1.0.0 (5) repeatedly crashed. A separate release-mode test installation reproduced the native failure on the connected Samsung SM-A253C, Android 16, without replacing or opening the learner's existing Michi installation.

The fatal error occurred before Flutter started:

```text
Unable to get provider androidx.startup.InitializationProvider
Failed to create an instance of androidx.work.impl.WorkDatabase
```

The AdMob Android dependency brings WorkManager 2.7.0 and Room 2.2.5. That Room version finds the generated database implementation through reflection. Its old consumer rule keeps database class names, but current R8 no longer implicitly preserves their no-argument constructors. Inspection of both the submitted version 5 AAB and the crashing release test APK confirmed that `WorkDatabase_Impl` had no constructor.

The app now applies AndroidX's explicit Room constructor keep rule through `android/app/proguard-rules.pro`. Release optimization stays enabled. The implementation follows the [upstream AndroidX correction](https://android.googlesource.com/platform/frameworks/support/+/e4765e38e27a3f4d86188b996df97a52403dff46%5E%21/).

The build number increases to 6 so the corrected bundle can replace version 5 in Google Play. Gradle's memory and worker limits also fit the development PC better; these do not change app runtime behavior.

## Required release checks

Run this against the actual finished bundle, rather than only checking source configuration:

```text
python tools/verify_android_startup.py build/app/outputs/bundle/release/app-release.aab
```

The verifier inspects compiled DEX and fails unless `WorkDatabase_Impl` has a public, implemented `()V` constructor. It deliberately fails on the rejected version 5 bundle. This guards against the specific startup regression; it complements cold-start device tests, bundle validation and signing verification.

## Verified replacement

On November 2, 2026, device-specific split APKs generated from the exact signed version 6 AAB passed three cold launches on an Android 7.0/API 24 x86_64 emulator. Each launch kept the production package process running, displayed normal online onboarding and produced no native application crash. The [onboarding screenshot](screenshots/android-startup-fixed-onboarding.png) records the tested screen. No learner account was used, and the existing Samsung installation was not changed during these emulator tests.

The same installation completed guest onboarding, reached [Home](screenshots/android-startup-fixed-home.png), opened an N5 practice session and checked a correct answer with feedback. The correct choice appeared in the second row in this observed question; see the [practice screenshot](screenshots/android-startup-fixed-practice.png). This was a fresh emulator guest session.

The constructor guard fails on the rejected version 5 AAB and passes on version 6. The replacement also passes bundletool validation, ZIP integrity, upload-signature verification and 16 KiB native-alignment checks. These are release artifact and emulator checks; Google sign-in, live ads and Play-distributed production attestation were not retested in this run.

Verified version 6: `Michi-Android-Release-1.0.1-6.aab`, version **1.0.1 (6)**, **86,828,594 bytes**. Later releases retain the fix; use the latest bundle identified in [the bundle handoff](ANDROID_APP_BUNDLE.md). SHA-256 of version 6:

```text
D6FBD0D81602C116E1BD732504A3FB6FA8CB97A50FB3DD84D7163592043391BC
```

See [version 6 native verification](android-startup-fix-verification.json) and [version 6 bundle validation](android-app-bundle-v6-verification.json). Bundles have not been uploaded by this task; local tests do not establish Google Play approval.
