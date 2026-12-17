# AdMob banner setup

Updated **2026-12-17, Asia/Tokyo**. Source version **`1.0.9+14`** adds compact preparation banners. The Android anchored adaptive Home banner was introduced in **`1.0.0+5`**, using `google_mobile_ads` **9.1.0**. The user confirmed the ad format is Banner. The version 8 and version 5 evidence below is historical.

| Android setting | Value |
| --- | --- |
| AdMob app ID | `ca-app-pub-2899987990324695~1247684749` |
| Banner ad unit | `ca-app-pub-2899987990324695/9049030985` |
| Google sample adaptive banner | `ca-app-pub-3940256099942544/9214589741` |
| Placement | Home; compact banners on Learn/Practice menus, course sections, quizzes and results |

The app ID belongs in Android's application metadata; the slash-separated unit ID belongs in the banner request. They are public client identifiers, not passwords. The integration follows Google's [Flutter setup](https://developers.google.com/admob/flutter/quick-start) and [banner guidance](https://developers.google.com/admob/flutter/banner).

## Preparation placement

All eight bundled courses (JLPT N5–N1, JFT-Basic, JPT and SSW) share the same section, quiz and results banner placement. Preparation screens use a compact 320 × 50 banner in reserved layout space. On quizzes it sits below the answer/Next/Finish controls with at least 16 logical pixels of padding before the advertising label. Answers and audio controls remain in the scrollable study area. Legacy quick practice and mock-test sessions also use the compact placement. Home retains its adaptive banner. Profile has no banner.

The shared banner waits for advertising permission and online readiness. It hides for the keyboard, inactive routes and background apps, disposes native ads when hidden and throttles transient retries. No interstitial or rewarded ads are introduced. Failed or unavailable ads do not block answering, audio or navigation.

## December 17 verification

Direct `flutter run` testing passed on the existing isolated Michi Preview, version 1.0.9+14, on Samsung SM-A253C / Android 16. The preview Dart files for these placements matched the production source. The SDK initialized in **own test** mode and logged requests, loaded callbacks and impression callbacks for exactly `ca-app-pub-2899987990324695/9049030985`. A visible **Test Ad** was checked on Home, N5 sections, vocabulary before/after answering, results and listening. No advertisement was clicked.

Two vocabulary answers and Next/Finish produced the expected second question and 2/2 result. A study-note dialog removed the banner. Listening exposed Pause and Resume while the ad stayed below the study area. Backgrounding produced no new banner request during the observed interval, and the banner returned after resuming. Checked app-process logs contained no banner failure, unhandled Flutter exception or native fatal error. Keyboard hiding, consent readiness, compact sizing and button separation passed automated widget checks. Flutter analysis found no issues and all **292 tests passed**.

Read-only AdMob inspection on December 17 showed this app still **Requires review**, while its dashboard recorded impressions in the last-seven-day reporting period. That dashboard history is separate from this registered-test-device run; test impressions do not establish production delivery for the updated code. UMP reported **FormError 3**, with no publisher privacy forms configured for the app ID; UMP itself returned permission to request ads on the tested phone. No consent override, publisher-account change or billing change was made. Public delivery remains subject to AdMob readiness and the publisher's privacy-message configuration.

The Play-installed Michi and its data were preserved. No release APK or app bundle was built or exported. Device-specific defines, identifiers, screenshots and raw logs remain private outside the repository. See [device test report](../DEVICE-TEST-REPORT.md).

## Version 8 verification

Version 8 adds bounded recovery for transient advertising startup and banner failures, including missing callbacks, with retries cancelled when Home is hidden or the app backgrounds. Non-presenting SDK operations have bounded waits; user-visible consent and privacy forms do not time out. A pending UMP update remains shared and blocks advertising until its current result can be checked. See [quality fixes](QUALITY_FIXES.md).

The registered-test-device debug APK passed on **Samsung SM-A253C, Android 16/API 36**. It requested exactly `ca-app-pub-2899987990324695/9049030985`, displayed a visible **Test Ad**, and emitted SDK loaded and impression callbacks. Two cold starts passed without an observed native fatal error or unhandled Flutter exception. Practice and Search had no banner; no new banner request was observed while backgrounded or offline. Home restored its test banner after resume and automatic network recovery. Existing account, saved session and study records were retained; the saved session was not opened or answered, and no advertisement was clicked. The phone's original network state was restored.

See [quality verification](android-quality-verification.json) and [sanitized device observations](android-quality-device.json). The tested artifact is `Michi-Android-QA-1.0.3-8-Own-Test.apk`, SHA-256 `F4C4774DC45D72D9BF3348F19F12E061C263A20C3D34F6AF2493A75C8CE166AF`. It uses the existing debug signer and registered test-device configuration; the separately validated production AAB, production Play Integrity and live production delivery were not device-tested by this check. Raw phone screenshots and process logs remain private and are excluded from the source handoff.

AdMob's last read-only status observation, on **November 2, 2026**, was **Requires review**. No account settings or review requests have been changed. The November 3 phone run reported UMP **FormError 3** for missing publisher messages, while its current `canRequestAds()` result allowed requests. No permission override or consent reset was used. Publisher privacy-message setup and AdMob approval remain pending for public monetization. The version 5 measurements below remain historical evidence.

## Privacy and request behavior

At each native app launch, the app requests a UMP consent-information update and displays any required form. It checks `canRequestAds()` before initializing the ad SDK or loading a banner. A completed update/form error can only proceed if UMP itself returns `true` from that permission check. A timed-out update that is still pending blocks requests even if a cached permission is true. There is no consent bypass or consent-state reset. Privacy options are exposed when UMP requires an entry point, and the banner is removed while that form is open. See Google's [UMP instructions](https://developers.google.com/admob/flutter/privacy).

Banner requests use `nonPersonalizedAds: true` and a maximum ad-content rating of `G`. These settings do not replace UMP permission, the publisher's account settings or required privacy disclosures. Ads are Android-only because only Android IDs were supplied. iOS, web and desktop do not request ads. No Firebase billing upgrade was made.

## Test and release modes

Default debug builds request the Google sample unit. Sample ads verify integration and rendering, but do not verify the supplied banner unit or the publisher's account.

To test the supplied unit on a physical device, first obtain its Google Mobile Ads test-device hash from the SDK log. Keep the test flags in a private local defines file outside the repository. Use the isolated Preview checkout with direct device testing:

```powershell
flutter run --debug --dart-define-from-file=PATH_TO_PRIVATE_AD_DEFINES
```

The file must set `MICHI_ADMOB_USE_OWN_UNIT` to `true` and `MICHI_ADMOB_TEST_DEVICE_IDS` to the registered device hash. Direct testing updates only the separately installed Preview app, preserving the Play-installed Michi and its data. Do not build or export release APKs or app bundles without the user's request.

Multiple test-device hashes can be comma-separated. Every hash must contain exactly 32 hexadecimal characters. Missing or invalid test-device configuration falls back to the Google sample unit. This value is an ad-SDK test-device hash, not an Android serial number or Firebase App Check token. Keep actual device hashes out of shared documentation.

Release builds use the supplied banner unit and ignore both developer test-device overrides. Do not use a release build to generate repeated test impressions or clicks. During device QA, confirm the returned creative is marked as a test ad and do not click it. Google's [test-ad guide](https://developers.google.com/admob/flutter/test-ads) distinguishes sample units from own-unit requests on registered test devices.

The existing Android pilot-signing and App Check limitations still apply. An APK marked debug or test is not evidence of a Google Play production release. See [MOBILE_RELEASE.md](MOBILE_RELEASE.md).

## Historical debug artifacts

| File | Advertising mode and scope |
| --- | --- |
| `Michi-Android.apk` | Canonical +5 debug pilot; Google sample banner |
| `Michi-Android-AdMob-Sample-Test.apk` | Identical copy of the canonical sample-mode APK |
| `Michi-Android-AdMob-Test.apk` | Supplied-unit test build configured for the tested Samsung only; Test Ad rendering and loaded/impression callbacks verified |
| `Michi-Android-Online-Test.apk` | Preserved historical +4 internet-required pilot; no +5 ad integration |

Do not install the Samsung-specific own-unit test APK on another phone for ad QA: that phone must first have its own ad-SDK test-device hash registered in a newly configured test build. The canonical sample APK is the safe default for further development testing. None of these debug artifacts is a public store release or evidence of live ad revenue.

The current version 8 artifacts are the production `Michi-Android-Release-1.0.3-8.aab`, the Samsung-specific `Michi-Android-QA-1.0.3-8-Own-Test.apk` and the `Michi-Flutter-source.zip` source handoff. Source debug builds default to the sample unit; release builds select the supplied unit. The test-device hash is excluded from source configuration and shared receipts. Check `pubspec.yaml` for the source version and use the matching receipts above.

## Historical version 5 verification

On Samsung, Google's sample banner rendered with a visible **Test Ad** label, and the SDK recorded `banner_loaded` and `banner_impression` for sample unit `/9214589741`. [Native sample screenshot](screenshots/android-admob-sample.png). Checked app-process logs showed no application errors.

Opening Practice removed the Home banner, and the existing saved-session Resume card remained visible. The saved session was not opened, submitted or cleared during this check. [Practice screenshot](screenshots/android-admob-practice.png).

UMP also reported **FormError 3: Publisher misconfiguration — no form(s) configured for input app ID**. Its actual `canRequestAds()` result was **true**, so the SDK initialized and the sample loaded. The app used that current UMP answer without bypassing or resetting consent. No consent form appeared in the observed run. EEA/other-jurisdiction consent forms have not been tested; the warning still requires publisher Privacy & messaging review.

An authenticated, read-only AdMob console inspection on Oct 15 confirmed that the supplied app is **michi**, Android, and the supplied unit is a **Banner**. The app status was **Requires review**. App store details were empty, with **Add** offered; no public store listing was linked in the observed settings. No active mediation groups or campaigns were shown. No account settings were changed and no review was requested. [Observed app overview](https://admob.google.com/v2/apps/1247684749/overview).

The supplied-unit test also passed on Samsung. The SDK initialized in **own test** mode, requested exactly `ca-app-pub-2899987990324695/9049030985`, and recorded `banner_loaded` followed by `banner_impression` for that exact unit. The native banner visibly displayed **Test Ad**. No ad was clicked. Update installation and cold launch passed, version code 5 was confirmed, and checked app-process logs showed no application errors. [Own-unit screenshot](screenshots/android-admob-own-unit.png).

Version 5 Flutter analysis passed with no issues, exit 0. Its complete Flutter suite passed **115/115**, exit 0, using `--no-pub --concurrency=2 --timeout=2m`. These are historical host checks for version 5, separate from the native ad evidence. The [version 5 advertising receipt](android-admob-verification.json) records sample rendering, supplied-unit test requests and production limits separately. The own-unit test result **does not establish live monetization, account approval or revenue**.

| Check | Historical version 5 result |
| --- | --- |
| Sample banner renders | Passed on Samsung: visible Test Ad, SDK loaded + impression |
| Home-only placement and saved session | Passed on Samsung: no banner on Practice; existing Resume card retained |
| Supplied unit on registered test device | Passed on Samsung: exact supplied ID, visible Test Ad, SDK loaded + impression |
| UMP permission | `canRequestAds()` true in tested runs despite FormError 3 warning; jurisdiction-specific forms untested |
| AdMob app and banner identity | Confirmed by read-only console inspection Oct 15 |
| App readiness / store association | Requires review; no store listing linked in observed settings |
| Flutter analysis / full host suite | No issues, exit 0; 115/115 tests, exit 0 |
| Live ads, account approval and revenue | Not verified |

Both +5 APK modes passed matching-certificate, 16 KiB alignment, payload integrity and private-credential absence checks:

| APK | Bytes | SHA-256 |
| --- | ---: | --- |
| `Michi-Android.apk` / identical `Michi-Android-AdMob-Sample-Test.apk` | 122,455,547 | `241B52058C4954A050AB62F36CEE31547892CE8F59548950B3D8F81C478AAE02` |
| `Michi-Android-AdMob-Test.apk` | 122,455,547 | `C4BDD14FD03D808FAB7590703280AF1A572573174435CB71B65246E5C6C73A1C` |

The second APK is the Samsung-specific supplied-unit test build. Equal file sizes do not make these APKs identical; their advertising configuration and checksums differ. Both are debug test artifacts, not store release builds.

## Publisher configuration

UMP reads privacy messages associated with this Android AdMob app ID. In AdMob, review **Privacy & messaging** for this app and publish the appropriate messages and privacy-policy URL for the audience served. If the SDK reports publisher misconfiguration or missing privacy configuration, complete that account setup and retest. The app must continue blocking ad requests while `canRequestAds()` is false; changing the banner ID or forcing permission is not a fix.

Before store publication, update the app's public privacy policy and Google Play Data safety responses to disclose the advertising SDK and the data handling that actually applies to the published configuration. Google's [Android ad-SDK disclosure guide](https://developers.google.com/admob/android/privacy/play-data-disclosure) describes the SDK's data practices; the operator must account for Michi's complete published configuration. Check ad-unit format, [app readiness](https://support.google.com/admob/answer/10564477) and account/policy status in AdMob if requests fail. A successful sample ad proves the SDK can render a test creative; an own-unit test proves only that tested request path. Neither result proves live ad availability, account approval or revenue.
