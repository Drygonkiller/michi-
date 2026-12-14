# Nepali language support

Release: **1.0.2+7** (Android version name 1.0.2, version code 7).

## Choosing Nepali

On a new installation, choose **नेपाली** in the **App language** dropdown on the first onboarding screen. The interface changes immediately, so the rest of onboarding can be completed in Nepali.

For an existing learner, open **Profile → Settings & language → App language** and choose **नेपाली**. These labels appear in the currently selected interface language.

The separate **Explanation language** setting controls the available question translations and explanations. It follows the app language until an explanation language has been explicitly selected. Learners can then use Nepali explanations with another interface language, or another explanation language with the Nepali interface.

## What this release covers

- Nepali onboarding, navigation, Home actions and study summaries, and the practice interface.
- Practice-session controls, question navigation, bookmarks, answer checking, report choices, session confirmations, and results controls.
- Account and Google sign-in controls, form labels, validation messages, and authored account notices.
- Existing Nepali question helper translations and answer explanations from the question library, selected with **Explanation language**. A question without an explanation in the selected language retains the existing English fallback.
- Named placeholders for question counts, study time, answer labels, and other changing interface values, preserving each value when Nepali word order differs.

The app bundles **Noto Sans Devanagari** for Nepali text, **Noto Sans JP** for Japanese, and **DM Sans** for the established interface. Their font files and license notices are included with the app; language display does not depend on downloading a font.

## Content boundaries

Japanese question prompts and answer options remain in Japanese for study and assessment. Selecting Nepali changes interface copy and available helper translations and explanations; it preserves question IDs, correct answers, and saved randomized answer order.

Lesson bodies and flashcard meanings remain in their authored English. This release does not translate all educational content into Nepali. New or unavailable interface translations retain their English fallback. Google account and advertising consent screens are provided by their respective SDKs and may use the device or account language.

The existing internet requirement remains in effect. Choosing a language does not grant offline study access.

## Validation

Verified on **November 2, 2026**:

- Flutter analysis passed with no issues; the complete suite passed **118/118**. Checks include first-screen Nepali selection through onboarding, independent explanation preferences, changing values, and Nepali practice instructions with Japanese content preserved.
- All **300** source questions contain Nepali helper translations and explanations. The existing online content was not republished for this interface update.
- The signed **1.0.2+7** AAB passes bundletool validation, upload-signature verification, ZIP integrity, private-value checks, 16 KiB native alignment and the compiled Room startup-constructor guard.
- Device-specific APK splits generated from that exact AAB passed the Android 7.0/API 24 x86_64 emulator check. Nepali [Home](screenshots/android-nepali-home.png), [practice controls and question counts](screenshots/android-nepali-practice.png), [question helper text](screenshots/android-nepali-question.png) and [answer feedback and explanation](screenshots/android-nepali-explanation.png) were visually checked. The practice sample used the emulator's isolated guest session.
- A cold launch retained Nepali and showed the translated connectivity gate. Tapping Retry restored online Home, and the app continued into practice without a native crash.

The tested version 7 bundle is preserved as `Michi-Android-Release-1.0.2-7.aab`: **86,884,712 bytes**, SHA-256 `2FDC75DFFA1EBF05A3158EA7A38A3C6CBD7F71A8E1B506E9516E3CDEAF84A068`. See [Nepali verification](android-nepali-verification.json) and [version 7 bundle validation](android-app-bundle-v7-verification.json).

The original learner phone/account was not changed. Google sign-in, live advertising, Play distribution and production attestation were not retested. The owned emulator was stopped and its temporary SDK test files restored. This release has not been uploaded to Google Play.
