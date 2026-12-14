# Michi mobile installation and release

Updated **2026-10-15, Asia/Tokyo**.

## Current `1.0.0+5`: Android Home banner

The current source adds the supplied Android AdMob banner on Home, with UMP permission checks and test-device safeguards. Debug builds default to Google's sample unit; release builds use the supplied unit. iOS/web/desktop ads are disabled. Both the Google sample banner and the supplied banner unit rendered on Samsung as **Test Ad**, with loaded/impression callbacks. The supplied-unit check requested the exact `/9049030985` unit in registered-device test mode; no ad was clicked. Current analysis found no issues and the complete host suite passed **115/115**, exit 0. See [android-admob-verification.json](android-admob-verification.json) and [ADMOB_SETUP.md](ADMOB_SETUP.md) for IDs, build options and the remaining publisher privacy setup.

The native Practice check showed no banner and retained the existing saved-session Resume card. That saved session was left unopened and unsubmitted. [Sample banner](screenshots/android-admob-sample.png) · [Practice check](screenshots/android-admob-practice.png).

`Michi-Android.apk` and `Michi-Android-AdMob-Sample-Test.apk` are identical +5 sample-mode debug pilots, **122,455,547 bytes**, SHA-256 **`241B52058C4954A050AB62F36CEE31547892CE8F59548950B3D8F81C478AAE02`**. `Michi-Android-AdMob-Test.apk` is a separate supplied-unit test build configured only for the tested Samsung, **122,455,547 bytes**, SHA-256 **`C4BDD14FD03D808FAB7590703280AF1A572573174435CB71B65246E5C6C73A1C`**. Its update installation and cold launch passed with version code 5, minimum SDK 24 and target SDK 36. Both modes passed matching-certificate, 16 KiB alignment, payload integrity and private-credential absence checks. Other phones need their own test-device configuration before supplied-unit QA.

`Michi-Flutter-source.zip` is the +5 source package. `Michi-Android-Online-Test.apk` remains the historical +4 build; the +4 checksum below identifies only that earlier pilot. None of these debug APKs establishes public release, live monetization or revenue.

UMP returned `canRequestAds()` true despite a **FormError 3 / no forms configured** warning; the app followed that permission answer without a bypass/reset. Jurisdiction-specific consent forms remain untested, and the publisher must review Privacy & messaging configuration.

Before store publication, complete the AdMob account/privacy-message setup and advertising privacy/Data safety disclosures as well as the existing owner-signing and production-attestation work. A test banner does not establish live monetization or account approval.

The Oct 15 read-only AdMob inspection confirmed the Android **michi** app and supplied Banner unit, but the app showed **Requires review** and no store listing linked in its observed settings. Review was not requested and account settings were not changed.

## Historical `1.0.0+4` device verification

The **`1.0.0+4` internet-required pilot passed Samsung installation and native offline/reconnect checks**. Firestore revision 2 is published/server-verified with 300 questions, and the installed library showed all 300. The existing Google account and saved-session Resume card remained. Host tests passed **87/87**, rule emulator tests **12/12**, production rules deployed and analysis found no issues. [Version +4 receipt](android-internet-required-verification.json) · [QA_STATUS.md](QA_STATUS.md).

## What the updated app requires

The canonical app requires working internet, Michi's Hosting health endpoint and a validated published Firestore library. Home/onboarding/study routes are blocked while unavailable, including when old questions are cached. Network-interface loss closes access immediately; periodic 15-second HTTPS probes detect Wi-Fi without internet with bounded timeouts. Reconnect and Retry verify access before resuming. Existing account, history and saved-session data are retained. See [INTERNET_REQUIRED.md](INTERNET_REQUIRED.md).

The server-verified published collection contains 300 original pilot questions, including the additional 200. Independent academic/translation review remains required. Questions and catalog updates come through Firestore, with active saved-session protection. Recorded listening audio has not been supplied, and full mock readiness remains conditional on required content.

## Android pilot build and installation

The real Firebase Android configuration for `app.michiprep.michi` is included. Google/Email Authentication and Firestore use `michi-japan-prep-20261013`. Hosting supplies its connectivity endpoint. Keep Storage/Functions and billing unchanged; they are not needed for the Firestore library.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --target-platform android-arm64 --dart-define=FIREBASE_APP_CHECK_DEBUG=true
```

Run analysis/tests and builds sequentially. The output is `build/app/outputs/flutter-apk/app-debug.apk`. A direct-install debug pilot needs its installation-specific App Check token registered privately by the owner. Never put that token in client files, screenshots or the APK. Release builds ignore the debug flag and use production providers.

Install an approved built APK on one connected device with:

```powershell
flutter devices
adb devices -l
adb -s DEVICE_ID install -r "C:/path/to/Michi-Android.apk"
```

Use the actual selected device ID. USB debugging requires a data cable, unlocked phone and accepted authorization. Update installation should preserve existing app data when the package and signing certificate match. A signing mismatch requires a deliberate data-preservation plan; do not remove a learner's installation as a routine retry.

The earlier **`1.0.0+4` arm64 debug APK** was **118,225,626 bytes**, SHA-256 **`A10B24516E3E9794F2B406CA1CC5EC16E94F335097E364A0238905ACDFF73B1C`**. Its payload, matching debug signing certificate, 16 KiB alignment, archive integrity and absence of private QA passwords/App Check tokens passed checks. [Version +4 receipt](android-internet-required-verification.json). This checksum does not identify the +5 APK aliases. Earlier +3 receipts and `Michi-Android-Guest.apk` also describe historical builds; the guest APK does not meet the internet-required behavior.

Users can connect through **Profile → Connect your account → Sign in with Google** and complete Google's chooser privately on the phone. Email/password remains available. The real Samsung Google identity must remain intact during update checks; do not use logout/cleanup fixtures or create QA practice records through it.

## Release and iOS builds

For a release APK:

```powershell
flutter build apk --release --no-tree-shake-icons
```

The icon flag avoids this Windows machine's blocked font-subset utility. Without `android/key.properties`, local release builds use the debug signing key for QA. Before Google Play distribution, configure owner signing, register the actual release/Play certificate fingerprints, refresh OAuth client configuration and verify production App Check on a real installation. Successful debug requests do not establish production attestation or Firestore App Check enforcement.

The iOS project contains its Firebase plist, matching Google client/callback identifiers, iOS 15 target and four localizations. Building and testing requires macOS, Xcode, the owner's signing team and a trusted iPhone:

```sh
flutter pub get
flutter devices
flutter run -d YOUR_IPHONE_ID
flutter build ipa --release
```

No iOS build/device pass has run on this Windows computer. APNs, notification delivery and Crashlytics symbol upload require their own configuration and checks. Native app builds use the included client registrations; web requires complete Firebase/reCAPTCHA build configuration. See [FIREBASE_SETUP.md](../FIREBASE_SETUP.md).

## Historical +4 verification matrix

| Area | Current evidence / remaining scope |
|---|---|
| Connected startup | Samsung update install/cold launch passed; Home and authenticated account retained |
| Offline startup | Final native cold start blocked with internet-required screen and no study controls |
| Running-app loss | Final native open app blocked after both network switches were disabled; no default network |
| Wi-Fi without internet | Host failed-probe/status tests passed; physical connected-Wi-Fi upstream failure/captive-router check not performed |
| Reconnect | Final native Home returned automatically without Retry; original Wi-Fi/mobile switches and signed account retained; timer policy passed host tests |
| Library | Native 300 shown, JFT 42 and each JLPT level 32; all nine server pages/checksums passed; corrupt/missing snapshot rejection covered by host tests |
| Updates | Native saved-session Resume card retained with no deferral warning; exact compatible-session data and incompatible deferral verified by host tests |
| Random choices | Passed host regressions; real saved session was left unopened and unsubmitted |
| Accounts | Existing Google session survived update/reconnect; wider account isolation/two-phone matrix uses separate QA identities |
| Cloud | Two-phone history/note/bookmark sync requires separate disposable-account testing |
| Accessibility | Small/large screens, large text, four languages, dark mode, screen reader, landscape |
| Media | Actual licensed recordings, replay policy and interruption only once audio assets exist |
| Reliability | Low storage, interrupted import, bounded network failure and recovery |

Current publication/server readback, host/security tests, clean analysis, APK installation and final native offline/reconnect checks passed. [Device record](device-verification.md) and [offline/reconnect receipt](android-internet-required-device.json) distinguish them from historical guest and Google checks. Android's UI automation bridge intermittently returned a null root/no XML, so final offline screens were verified directly with app screenshots; no runtime failure or checked app error was observed. Guest fixtures deliberately bypass production connectivity and cannot prove this gate. Run native activity/logout fixtures only on QA installations because Authentication/preferences are shared by the installation.

## Public-release boundary

Independent educator/native-speaker/translation review and recorded listening content remain required. Complete the device matrix, production attestation and owner signing; provide the operator's support contact, hosted privacy policy and deletion-request route; prepare store declarations and obtain release approval. Storage/Functions, trusted account deletion, server rankings and announcement dispatch remain inactive in the selected free setup. This checklist does not authorize billing or optional backend deployment.
