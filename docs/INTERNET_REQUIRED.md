# Internet-required app behavior

Updated **2026-10-15, Asia/Tokyo**. Version **`1.0.0+4` passed Samsung installation and native offline/reconnect checks**. Firestore revision 2 publication/server readback passed, the phone showed 300 questions, Flutter tests passed **87/87**, current rule emulator tests **12/12**, production rules deployed and analysis found no issues. [Current verification](android-internet-required-verification.json) · [Native offline/reconnect receipt](android-internet-required-device.json).

## Access rule

The normal application sets `requireInternet: true` and creates its repository with `seedStarter: false`. Before opening onboarding, Home or study routes it requires:

1. A fresh HTTPS response from [Michi's own connectivity endpoint](https://michi-japan-prep-20261013.web.app/connectivity.json), with the expected project/service identity and availability value.
2. A real Firestore server response for the published library manifest and every referenced page, validated before use.

No internet, unavailable service, missing publication, invalid content or failed integrity check leaves the app on the internet-required/unavailable screen with Retry. A signed-in account, existing SQLite database, saved session or cached Firestore document does not bypass this gate. A network connection alone does not guarantee Michi's services are reachable.

## Disconnect, resume and reconnect

Network-interface loss blocks access immediately when the platform delivers its connectivity event. When Wi-Fi stays connected but internet stops, the app probes HTTPS every **15 seconds**. The native-interface check is bounded to 3 seconds and the probe to 6 seconds; detection therefore follows the next scheduled check plus its bounded wait. It is not an instantaneous guarantee for every network failure. Redirected captive-portal pages or unexpected responses are rejected.

Startup, foreground resume, network reconnect and Retry recheck access. Disconnecting retains the current account, progress and saved session; it does not erase learner data. Study screens remain unavailable until connectivity and library access are verified again. An active timed session retains its existing deadline, so reconnecting does not reset an exam timer. A host regression with a real cached timed session verifies it waits behind the offline gate and submits only once after reconnect. Audio playback also pauses when the network gate closes; actual recording/hardware playback is unverified because recorded assets have not been supplied.

On the final Samsung APK, turning off Wi-Fi/mobile data produced the internet-required screen in the running app and after a cold start, with no active default network or study controls. Restoring the original Wi-Fi/mobile switches returned Home automatically without tapping Retry. The existing Google account and saved-session Resume card remained. The saved session was not opened or submitted for the check. Connected Wi-Fi with failed upstream internet is covered by probe tests; it was not separately reproduced on this phone.

## Online library and updates

The authoritative manifest is **`online_library/current`**, with immutable revision pages in **`online_library_pages`**. The client deliberately uses **`Source.server`**, validates page SHA-256 values, combined content checksum, bounded size/count, schema, answer references and original-pilot review state, then imports transactionally into SQLite. A failed import leaves stored data intact while access remains blocked until a valid library is available.

The published revision **2** contains 300 original pilot questions, including 200 new items. All nine pages passed anonymous server readback and checksums on Oct 15; the catalog has 22 lessons, 48 vocabulary cards and 20 kanji cards. [Publication receipt](online-library-publication.json) · [Server receipt](online-library-server-verification.json). Independent educational/translation review remains required. A future publication advances the manifest to a newer revision only after its complete pages exist. Startup/reconnect or **Question library → Refresh questions** can receive updates without replacing the APK. During atomic import, the full serialized data of every active saved question must exactly match the validated replacement. Compatible additions can apply immediately while saved session JSON stays untouched. Changed, missing or malformed active questions defer replacement until the saved session is finished. General package import/delete/restore session guards remain unchanged.

SQLite stores a validated working copy, personal study records and saved answer/choice order. That cache supports consistency and restart recovery while connected. **It is not an offline mode.** Bundled historical starter files remain authoring/QA source and are not automatically seeded by normal `main`.

## Free-service scope

Authentication, Firestore and Firebase Hosting serve this design. The Hosting endpoint was deployed on Oct 13 to `michi-japan-prep-20261013` and rechecked on Oct 15 with HTTP 200 and no-store cache headers. No Storage bucket or Cloud Functions deployment is needed for this Firestore library. Billing remains unlinked and the optional trusted backend stays disabled. Service quotas or outages may make the app unavailable; cached content intentionally does not open a fallback.

The 300 items are original pilot practice, not academically approved official questions or a full syllabus. Recorded listening audio has not been added. See [CONTENT_REVIEW.md](CONTENT_REVIEW.md) for review boundaries and [LIVE_ONLINE_STATUS.md](LIVE_ONLINE_STATUS.md) for service status.
