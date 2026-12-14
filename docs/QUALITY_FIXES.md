# Reliability and advertising recovery

Release: **1.0.3+8**. The complete Flutter suite passed **178/178** on November 3, 2026; a separate targeted regression run passed **37/37**, and analysis passed with no issues. The signed release bundle passed [validation](android-app-bundle-verification.json), and a separate registered-test-device debug APK passed the native Samsung checks below. See [quality verification](android-quality-verification.json) and [sanitized phone results](android-quality-device.json). The previous release is preserved with [version 7 evidence](android-app-bundle-v7-verification.json).

## Practice and review

Rapid taps on a study action share one start operation, including the saved-session prompt. Flashcard grading accepts one save at a time and keeps the current card available for retry if saving fails. An abandoned session setup does not start a timer after its screen closes. Answer saves already queued before navigation keep a valid repository reference and can finish after the screen closes.

The internet-required practice setup uses the already validated server catalog rather than issuing a second exam-configuration request. This removes an unnecessary network wait when opening a mock setup.

## Connection, search and settings

A temporary library failure can retry automatically after 1, 3 and 8 seconds while the same foreground connection remains valid. Pausing, disconnecting or disposing the controller cancels those retries. Manual Retry invalidates stale work before requesting a fresh activation. Connectivity probes share one in-flight check for the same connection; an interface change requires a fresh successful check. These changes preserve the fresh-internet and validated-library gate.

Search clears results immediately for blank input, waits 250 ms after typing and discards old results that finish after a newer query. Failed searches expose Retry and clear the loading state. Library track counts use a grouped SQL count rather than loading and decoding every question. The screen reuses those counts until the library identity changes and exposes Retry on a query failure.

Study preference changes return after the local preference and account-bound pending update are saved. Cloud delivery runs in the background. Serialized staging retains the latest rapid changes and rejects updates for an account that has changed. A newer statistics refresh cannot be overwritten by an older result that finishes late.

## Advertising

The supplied Android banner unit remains `ca-app-pub-2899987990324695/9049030985`. Banner loading now has a 45-second timeout and up to three delayed retries, after 30 seconds, 1 minute and 2 minutes. Invalid requests do not retry. Hiding Home, losing permission, backgrounding or disposing the widget cancels pending retries and disposes its banner. Late callbacks from a retired banner do not restore it.

Advertising initialization can recover from transient failures on a later connection or resume event, with a 30-second cooldown and a bounded attempt budget. Non-presenting SDK operations have timeouts. User-visible consent and privacy forms are never timed out. A pending consent update remains shared, and its late completion cannot independently start advertising; a current UMP permission result remains necessary.

AdMob's last read-only status observation, on **November 2, 2026**, was **Requires review**. The November 3 phone run reported UMP **FormError 3** for missing publisher messages, while its current `canRequestAds()` result allowed requests. No permission override or consent reset was used. Publisher privacy-message setup and AdMob approval remain pending for public monetization. Native checks must distinguish a visible **Test Ad** and SDK callbacks from live inventory or revenue. No live monetization or public Play distribution result is claimed. See Google's [test-ad guidance](https://developers.google.com/admob/flutter/test-ads), [UMP guidance](https://developers.google.com/admob/flutter/privacy) and [app-readiness process](https://support.google.com/admob/answer/10564477).

## Verification and limits

The complete Flutter suite passed **178/178**, exit 0, with `--no-pub --concurrency=2 --timeout=2m`. A separate targeted run passed **37/37**, exit 0. These cases include duplicate actions, failed saves, route disposal, stale results, durable preference staging, online recovery, consent boundaries and banner retry cancellation. The targeted run overlaps the full suite and is not an additional count of distinct tests.

Flutter analysis passed with **no issues**, exit 0. The signed AAB passed bundletool validation, upload-signature verification, ZIP integrity, non-debuggable configuration, private-value scans, 16 KiB native alignment and the compiled startup-constructor regression check. The final artifact is **86,934,299 bytes**, SHA-256 `1DDE00DA4BC408C4C3C41FB7D13FE3CF59D6A0AA13A6F48527462F65DF3A54D7`; see [bundle handoff](ANDROID_APP_BUNDLE.md).

The registered-test-device debug APK passed on **Samsung SM-A253C, Android 16/API 36, arm64**:

- Two cold starts kept the app running, with no observed native fatal error or unhandled Flutter exception in the checked process logs.
- The exact supplied banner unit rendered a visible **Test Ad** and emitted SDK loaded and impression callbacks. Practice and Search had no banner. No new request was observed while backgrounded or offline; Home restored its test banner after resume and reconnect.
- Searching for `water` displayed two lesson matches without a persistent spinner; clearing the query returned to the empty state.
- A brief cellular disconnect showed the internet-required gate and removed study controls and the banner. Restoring the original network returned to Home automatically without tapping Retry.
- The account and saved-session Resume card remained intact after update, reconnect and cold start. The saved session was not opened or answered, and no new learner activity or ad clicks were performed. The phone was left on Home with its original network state restored.

The tested debug APK is `Michi-Android-QA-1.0.3-8-Own-Test.apk`, SHA-256 `F4C4774DC45D72D9BF3348F19F12E061C263A20C3D34F6AF2493A75C8CE166AF`. The production-signed AAB, production attestation and Play-distributed behavior were not device-tested by this check. Raw phone screenshots and process logs remain private; the source handoff contains sanitized observations only.

These changes remove specific waits and repeated work. Navigation was observed responsive, but no release frame-rate or jank benchmark, exhaustive device coverage or guarantee that every possible bug is fixed is claimed. This work did not upload or publish the app to Google Play or enable paid Firebase services.
