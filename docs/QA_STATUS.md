# Michi QA status

Updated **2026-11-03, Asia/Tokyo**. Record confirmed command/device results separately from implementation. Earlier test counts remain evidence for their recorded versions.

## Current `1.0.3+8`: reliability and advertising recovery

The source includes fixes for duplicate study starts, repeated flashcard grading, asynchronous work after route disposal, stale search/statistics results, blocked preference saves and interrupted online-library or banner loading. Library counts now use an aggregate query with a screen-level cache. See [quality fixes and verification scope](QUALITY_FIXES.md).

On **November 3**, the complete version 8 Flutter suite passed **178/178**, exit 0, using `--no-pub --concurrency=2 --timeout=2m`. A targeted regression run also passed **37/37**, exit 0; these are a subset checked separately, not 37 additional distinct tests. Flutter analysis passed with **no issues**, exit 0. This host run covers duplicate actions, route disposal, failed saves, stale results, account-bound preference staging, connectivity recovery and consent/banner behavior. The signed version 8 AAB passed bundletool, ZIP, upload-signature, non-debuggable configuration, private-value, 16 KiB native-alignment and compiled startup-constructor checks; see [bundle receipt](android-app-bundle-verification.json). Current host and native results are in [quality verification](android-quality-verification.json) and [sanitized phone results](android-quality-device.json). Previous version counts below remain historical evidence.

The separate debug QA APK passed on **Samsung SM-A253C, Android 16/API 36**: two cold starts without observed native fatal or unhandled Flutter errors; the supplied unit displayed **Test Ad** with loaded/impression callbacks; no banner on Practice or Search; no new requests observed while backgrounded or offline; test banner returned on Home after resume and reconnect. Search for `water` rendered two lesson matches and cleared correctly. The internet-required gate closed during a brief cellular disconnect and returned to Home automatically without Retry. Existing account and saved-session data remained intact; no session was opened or answered, no new learner activity was submitted, and no ad was clicked. The original network state was restored and the app was left on Home.

The final signed AAB is a separate, validated artifact; its production attestation and Play-distributed behavior were not phone-tested by the debug QA check. Raw phone screenshots and process logs are private and excluded from the source handoff. Navigation was observed responsive; no release FPS or jank benchmark was performed.

AdMob's last read-only status observation, on **November 2, 2026**, was **Requires review**. The November 3 phone run reported UMP FormError 3 for missing publisher messages; its current `canRequestAds()` result allowed requests without a permission override or consent reset. Publisher privacy-message setup and account approval remain pending for public monetization; live delivery and revenue are not established.

## Historical `1.0.2+7`: Nepali language improvements

The complete Flutter suite passes **118/118** on November 2, including first-screen Nepali selection through onboarding, interface/explanation language behavior, parameterized Nepali text and localized practice instructions with Japanese content preserved. The internet gate, randomized choice IDs/resume order, scoring, saved-session protections, Google UI boundaries and consent/banner behavior remain covered by the full suite. This test run uses local fixtures and does not establish new production sign-in or live ad delivery.

See [Nepali scope and release validation](NEPALI_LANGUAGE.md). Version 7 retains the explicit Room constructor keep rule described below.

Final analysis passed with no issues. The signed version 7 bundle passes structural, upload-signature, 16 KiB native-alignment, private-value and compiled Room-constructor checks. APK splits from that exact bundle pass the API 24 emulator language check: readable Nepali Home, practice buttons, question helper text and answer explanation; language retained after cold launch; app process running without a native crash. The initial cold launch showed the Nepali connectivity gate; Retry restored online Home. See [version 7 verification](android-nepali-verification.json) and [version 7 bundle receipt](android-app-bundle-v7-verification.json). No Google Play upload was performed.

## Historical `1.0.1+6`: Android startup crash fix

The rejected version 5 AAB and a crashing release QA APK both lack the public `WorkDatabase_Impl()` constructor. The isolated Samsung QA installation reproduced a native Room/WorkManager initialization failure before Flutter started. Version 6 applies AndroidX's explicit constructor keep rule and retains release optimization.

The finished version 6 AAB passes the compiled-constructor guard, bundletool validation, ZIP integrity, upload-signature verification and 16 KiB native-alignment checks. Device-specific split APKs generated from that exact AAB pass three cold launches on the Android 7.0/API 24 x86_64 emulator: the process remains running, normal onboarding is visible and no native application crash is detected. The user's existing Samsung installation and Google account were not changed. No Google Play upload or review approval is claimed.

The same emulator installation completed fresh guest onboarding, reached Home, opened an N5 practice session and displayed correct-answer feedback after selecting row 2. Google sign-in and live ad delivery were not retested during this run.

See [root cause and fix](ANDROID_STARTUP_FIX.md), [native verification](android-startup-fix-verification.json) and [version 6 signed bundle verification](android-app-bundle-v6-verification.json). The 115 Flutter tests below are the historical version 5 run; they were not rerun for this native release-rule change.

## Historical `1.0.0+5`: Android Home banner

The app integrates the supplied AdMob app/banner IDs with `google_mobile_ads` 9.1.0. UMP permission gates SDK initialization and ad requests. Debug defaults to Google's sample unit; the owner's unit requires explicit test-device configuration. Release uses the owner's unit. iOS/web/desktop ads are disabled. See [ADMOB_SETUP.md](ADMOB_SETUP.md).

The Google sample banner passed on Samsung: **Test Ad** was visible and SDK `banner_loaded` + `banner_impression` were recorded for `/9214589741`. Checked app-process logs showed no application errors. UMP reported **FormError 3 / no forms configured**, but its actual `canRequestAds()` result was **true**; the app followed that answer without bypass/reset. No consent form appeared in this observed run. EEA/other-jurisdiction forms remain untested. See the [sample screenshot](screenshots/android-admob-sample.png).

The banner disappeared when Practice opened. The existing saved-session Resume card remained, and the session was not opened, submitted or cleared. See the [Practice screenshot](screenshots/android-admob-practice.png).

The supplied-unit test passed on Samsung: the SDK initialized in **own test** mode, requested the exact supplied unit `/9049030985`, then recorded `banner_loaded` and `banner_impression` for it. The native banner displayed **Test Ad**; no ad was clicked. Update install and cold launch passed, version code 5 was confirmed, and checked app-process logs showed no application errors. [Own-unit screenshot](screenshots/android-admob-own-unit.png).

Version 5 Flutter analysis passed with **no issues**, exit 0. Its complete Flutter suite passed **115/115**, exit 0, using `--no-pub --concurrency=2 --timeout=2m`. Both +5 APK modes passed payload integrity, matching-certificate, 16 KiB alignment and private-credential absence checks. See [android-admob-verification.json](android-admob-verification.json), with sample rendering, supplied-unit test requests and production limits recorded separately. **Live ads, account approval and revenue are not verified.** Existing +4 results below are historical evidence for that version.

Read-only AdMob console inspection on Oct 15 confirmed the Android **michi** app and exact supplied Banner unit. The app showed **Requires review**, with no store listing linked in the observed settings. Account approval/live monetization are not established. No account settings or review request were changed.

## Historical `1.0.0+4`: internet-required change

| Check | Status |
|---|---|
| Authored question count | 300 in source: 100 existing + 200 new |
| Original pilot structural validation | Passed publisher validation for all 300 questions / nine pages; independent educator/translation review still required |
| Firestore library publication and server readback | Passed Oct 15: revision 2, 300 unique questions, nine pages, all checksums and four explanation languages verified; [publication](online-library-publication.json), [server readback](online-library-server-verification.json) |
| Hosting connectivity endpoint | HTTP 200 / no-store response reverified Oct 15; native offline/reconnect gate passed |
| Flutter analysis | Passed Oct 15: no issues, exit 0 |
| Full unit/widget suite | Passed Oct 15: **87/87**, exit 0; original 65 + online library 9 + internet-required 13 |
| Targeted core + online library regression | Passed Oct 15: **29/29** after saved-session compatibility fix |
| Current security rules | Emulator checks **12/12**, exit 0; production Firestore rules deployment succeeded |
| Android APK build, checksum and archive audit | Passed: version +4 arm64 debug APK 118,225,626 bytes; matching payload/certificate, 16 KiB alignment, archive and private-token/password absence checks; [receipt](android-internet-required-verification.json) |
| Samsung update install / authenticated launch | Passed: normal `main` +4 installed/cold-launched; existing Google account retained |
| Offline cold start blocks study | Passed host and final native check: internet-required screen, no study controls/default network |
| Running-app disconnect blocks access | Passed host and final native check; the real saved practice session was not opened/submitted |
| Reconnect restores access without erasing session/account | Passed: Home returned automatically without Retry; Google account and saved-session Resume card retained; original Wi-Fi/mobile states restored |
| Wi-Fi without internet / failed health response | Host failed-probe/response tests passed; connected Wi-Fi upstream failure was not separately reproduced on the phone |
| 300-question server library visible on phone | Passed: 300 shown; JFT-Basic 42 and each JLPT level 32 observed |
| Question randomization / saved-session preservation | Host regression passed; native saved-session Resume card retained with no update deferral warning; saved session not opened or modified |

Implemented source uses a global connectivity/library gate, `seedStarter: false` in normal `main`, Firestore server-only bounded page reads, checksum/schema validation and atomic import. Network-interface loss closes access immediately; periodic HTTPS checks every 15 seconds detect an interface without internet with bounded timeouts. No bundled/cache fallback grants study access. Local data remains for session safety. See [INTERNET_REQUIRED.md](INTERNET_REQUIRED.md).

The 13 internet-required tests include an actual cached timed practice session that waits behind the offline gate and submits once after reconnect. The nine online-library tests cover compatible additions preserving the exact saved session and study records; a changed, missing or malformed active question still defers the update. The compatibility check compares full serialized question data inside the import transaction and never rewrites saved session JSON. General package import/delete/restore guards remain unchanged. Source also pauses audio playback when network access closes; no supplied recording or hardware-audio pass is claimed.

Version +4 native receipts: [APK/device verification](android-internet-required-verification.json), [offline/reconnect verification](android-internet-required-device.json). Offline states were visually verified with native screenshots when Android's UI automation bridge intermittently returned a null root/no XML; this is a harness limitation, with no runtime failure or checked app-process errors. The installed real Google session was preserved; no QA practice activity or logout/cleanup fixture was run through it.

## Historical verification

| Date/build | Observed result | Evidence |
|---|---|---|
| Oct 13, `1.0.0+3` | Analysis passed with no issues; host suite **65/65** including five Google UI/profile tests | [Google receipt](android-google-verification.json) |
| Oct 13, `1.0.0+3` | Normal arm64 debug APK built/installed; native chooser opened; human completed Google login; initial Firestore preferences and authenticated cold reopen passed | [Google receipt](android-google-verification.json), [Google notes](GOOGLE_SIGN_IN.md) |
| Oct 13, `1.0.0+2` | Earlier normal connected pilot installation/onboarding/cold reopen, reachable guest Profile | [Earlier pilot](android-online-verification.json) |
| Oct 13, live disposable QA account | Real Email/Password sign-in, server catalog, note/bookmark/history/progress upload, logout isolation, same-phone restore, no duplicate retry, selected access denials | [Live receipt](live-cloud-results.json) |
| Oct 13, cleanup | Disposable QA Auth account and Firestore user tree deleted and verified | [Cleanup receipt](live-cloud-cleanup.json) |
| Oct 11, guest | Native five-question study and SQLite reopen scenario; separate normal release startup/onboarding persistence passed on Samsung | [Device record](device-verification.md), [release receipt](android-release-verification.json) |
| Oct 11, local backend | Functions unit tests **14/14**, Firestore/Storage emulator tests **11/11** | Historical local checks; Storage/Functions not deployed |

The historical Samsung is **SM-A253C, Android 16/API 36**. Google login evidence covers initial preferences and staying signed in, not practice uploads or two-phone restore through the learner's Google account. Earlier upload/restore used a disposable account on the same phone. Registered debug App Check token acquisition does not prove production Play Integrity/App Attest or Firestore enforcement.

## Coverage and release limits

Existing automated coverage includes scoring; stable randomized choice IDs and resume order; content/schema/media validation; atomic imports/rollback and active-session protections; saved history/outbox/idempotence/conflicts; account serialization/isolation and bounded cloud waits; Google button cancel/busy/safe-error/profile boundaries; mock readiness; localization/layout basics; transcript visibility and saved audio replay policy. Test existence does not prove a current run or device audio.

The 300 authored original pilot items still require independent Japanese/academic and Nepali/Hindi translation review. Recorded audio has not been added and complete mocks remain blocked when required content is insufficient. Additional Android models, iPhone, accessibility, low storage, large-library performance, two-phone sync, notifications/diagnostics and production attestation remain open.

The selected project uses free Authentication, Firestore and Hosting. Billing is not linked; Storage/Functions, trusted account deletion, Storage package publishing/download, server-generated rankings and announcement dispatch are unavailable. `MICHI_ENABLE_CLOUD_FUNCTIONS` remains false by default. No optional backend deployment or billing is authorized by this checklist. See [MOBILE_RELEASE.md](MOBILE_RELEASE.md), [CONTENT_REVIEW.md](CONTENT_REVIEW.md) and [LIVE_ONLINE_STATUS.md](LIVE_ONLINE_STATUS.md).
