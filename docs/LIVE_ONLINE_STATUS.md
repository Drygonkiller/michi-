# Michi online service status

Updated **2026-10-15, Asia/Tokyo**. The owner selected free sign-in/sync and subsequently requested more questions and internet-required app access.

## Current `1.0.0+5`: Android Home banner

The current source adds the user's Android AdMob app/banner IDs and an adaptive Home banner. Advertising uses UMP permission checks, non-personalized requests and G-rated content filtering. Debug defaults to Google's sample unit; own-unit testing requires the explicit test-device configuration described in [ADMOB_SETUP.md](ADMOB_SETUP.md). iOS/web/desktop ads are disabled. No Firebase service or billing upgrade was made.

Google's sample banner and the supplied banner unit both passed on Samsung: **Test Ad** was visible and loaded/impression callbacks were recorded. The supplied-unit test initialized in **own test** mode and requested the exact `/9049030985` unit; no ad was clicked. The banner disappeared on Practice, and the existing saved-session Resume card remained unopened and unsubmitted. Current Flutter analysis found no issues and the complete suite passed **115/115**, exit 0. [Advertising receipt](android-admob-verification.json) · [Own-unit screenshot](screenshots/android-admob-own-unit.png).

UMP warned **FormError 3 / no forms configured**, but its actual `canRequestAds()` answer was **true**, which the app honored without bypass/reset. Jurisdiction-specific forms remain untested. A sample banner or supplied-unit test does not establish **live monetization, account approval or revenue**. AdMob Privacy & messaging configuration and public advertising disclosures remain publisher tasks.

A read-only AdMob console inspection on Oct 15 confirmed **michi**, Android, and the exact supplied Banner unit. Its status was **Requires review**; no store listing was linked in the observed app settings. No active mediation groups/campaigns were shown. No settings were changed and no review was requested.

## Historical `1.0.0+4`: internet-required pilot

Version **`1.0.0+4`** adds a global internet gate and a server-hosted study library. **300 original pilot questions are published**: the previous 100 plus 200 new items. Firestore revision **2**, all nine pages and checksums passed anonymous server readback. Its full Flutter suite passed **87/87**, rule emulator tests **12/12**, production rules deployed and analysis found no issues. That version's APK installed/cold-launched on Samsung and showed **300**, with the Google account and saved-session Resume card retained. Running-app and cold-start offline access were blocked; reconnect returned Home automatically. Independent academic/translation review is still required. [Version +4 APK/device verification](android-internet-required-verification.json) · [Publication](online-library-publication.json) · [Server verification](online-library-server-verification.json).

The canonical app starts with `seedStarter: false` and requires both its fresh HTTPS health check and a validated Firestore library. The library manifest is `online_library/current`; immutable bounded pages are under `online_library_pages`. Reads use `Source.server`, with page checksums, schema/answer validation and transactional local import. Missing/unpublished/corrupt/server-unreachable content blocks access instead of falling back to bundled or cached study material. Compatible additions can apply with a saved session only when every active question is exactly unchanged. Changed, missing or malformed active questions defer the update; the saved session itself is never rewritten.

The project's [Hosting health endpoint](https://michi-japan-prep-20261013.web.app/connectivity.json) was deployed on Oct 13. Network-interface loss closes access immediately; a periodic 15-second HTTPS check detects Wi-Fi with no internet, subject to bounded request timeouts. Startup, resume, reconnect and Retry verify connectivity and the library before granting access. This detects availability of Michi's required service, not arbitrary websites. See [INTERNET_REQUIRED.md](INTERNET_REQUIRED.md).

SQLite and media caches support session safety and integrity. Their presence does not permit offline study. Existing learner records are retained; disconnecting does not log out or erase the account. Future library versions can reach phones through Firestore without an APK replacement.

## Active services and boundaries

| Item | State |
|---|---|
| Firebase project | `michi-japan-prep-20261013` — [Console](https://console.firebase.google.com/project/michi-japan-prep-20261013/overview) |
| Native identifiers | Android package / iOS bundle `app.michiprep.michi`; real client files included |
| Firestore | Tokyo `asia-northeast1`; deletion protection enabled; current rules deployed after 12/12 emulator checks |
| Authentication | Google and Email/Password configured; existing Google session retained after the current update/reconnect |
| Hosting | Endpoint HTTP 200/no-store verified Oct 15; current native offline/reconnect gate passed |
| Firestore library | Revision 2 published; nine server-read pages/checksums verified; 300 unique original pilot questions |
| Billing | Checked Oct 15: false; no billing account linked |
| Storage / Cloud Functions | Not deployed; no billing or deployment authorized |
| Trusted features | Account deletion, Storage package publication/download, server rankings and announcement dispatch unavailable; callable flag defaults false |
| App Check | Registered Samsung debug installation tested historically; production attestation/enforcement not established |

## Historical live evidence

**Oct 13, `1.0.0+3`:** Google-enabled normal arm64 debug pilot built/installed on Samsung SM-A253C, Android 16/API 36. The human selected their Google account privately; account connection, initial goal/language/level/exam preference sync and authenticated cold reopen passed. Analysis found no issues and host tests passed **65/65**. This is evidence for Google sign-in, not the new internet gate or 300-question library. [Google receipt](android-google-verification.json) · [Google setup](GOOGLE_SIGN_IN.md).

**Oct 13, earlier live fixture:** a disposable Email/Password account passed real Firestore catalog fetch, note/bookmark/history/progress upload, isolated local logout clearance, same-phone server restore, retry idempotence and selected authorization denials. The test obtained its registered debug App Check token. [Live receipt](live-cloud-results.json). Its disposable account and Firestore tree were removed and verified: [cleanup](live-cloud-cleanup.json).

**Oct 11:** guest integration and normal guest release startup/persistence passed. Those offline fixtures describe the historical guest build. [Device record](device-verification.md).

## Delivery and remaining checks

The canonical `Michi-Android.apk` is the +5 sample-mode debug pilot, identical to `Michi-Android-AdMob-Sample-Test.apk`: **122,455,547 bytes**, SHA-256 **`241B52058C4954A050AB62F36CEE31547892CE8F59548950B3D8F81C478AAE02`**. The separate Samsung-specific `Michi-Android-AdMob-Test.apk` is also **122,455,547 bytes**, with SHA-256 **`C4BDD14FD03D808FAB7590703280AF1A572573174435CB71B65246E5C6C73A1C`**. Its update install and cold launch passed with version code 5. Both modes passed payload integrity, matching-certificate, 16 KiB alignment and private-credential absence checks. Other phones need their own test-device configuration before supplied-unit QA. `Michi-Flutter-source.zip` is the +5 source package. See the [advertising receipt](android-admob-verification.json). Debug test artifacts do not establish public release, live monetization or revenue.

`Michi-Android-Online-Test.apk` preserves the earlier **`1.0.0+4` arm64 debug pilot**, **118,225,626 bytes**, SHA-256 **`A10B24516E3E9794F2B406CA1CC5EC16E94F335097E364A0238905ACDFF73B1C`**. Its payload, 16 KiB alignment, matching debug certificate, archive integrity and absence of private test passwords/App Check tokens were checked. [Version +4 receipt](android-internet-required-verification.json). This is historical evidence, not the +5 checksum. `Michi-Android-Guest.apk` is a historical offline guest build and does not satisfy the internet-required behavior.

The final device check visually verified offline screens using native app screenshots because Android's UI automation bridge intermittently returned a null root/no XML. This limited the inspection harness; no runtime app failure was observed. Both original network switches were restored, automatic reconnect succeeded and checked app-process logs contained no errors. [Offline/reconnect receipt](android-internet-required-device.json).

Additional debug phones require private installation-specific App Check registration. Never package debug tokens, QA passwords, real account emails/UIDs or account-chooser screenshots. Run activity/logout/cleanup fixtures only against disposable QA identities; preserve the real Google account already signed in on the Samsung.

Still open: additional Android devices, iOS on a Mac/iPhone, production attestation, two-phone sync, real recorded listening audio, independent content review, operator support/privacy details and store signing/distribution. Connected Wi-Fi with failed upstream internet was covered by host probes, not separately reproduced on Samsung. The app remains an independent pilot collection, not a complete official syllabus.
