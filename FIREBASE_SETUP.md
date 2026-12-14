# Connect Michi to Firebase

Updated **2026-10-15, Asia/Tokyo**. The **`1.0.0+4` internet-required update passed Samsung verification**. The 300-question original pilot library is published as revision 2; all nine pages passed anonymous server readback/checksums. The installed APK showed 300 questions, retained the existing Google account and saved-session Resume card, blocked running/cold-start access offline and returned Home automatically after reconnect. Flutter host tests passed **87/87**, current Firestore-rule emulator tests **12/12**, production rules deployed and analysis found no issues. [Current verification](docs/android-internet-required-verification.json). Independent educational review remains required; historical Oct 13 results concern those earlier builds.

The active project is **`michi-japan-prep-20261013`**. Email/password Authentication, the Google provider and Firestore support sign-in and study sync. For the Android and Apple client registrations of **`app.michiprep.michi`**, download the platform configuration from your authorized Firebase account and save it locally as `android/app/google-services.json` or `ios/Runner/GoogleService-Info.plist`. The Apple plist is in Runner's resource target. Git excludes both client files and admin credentials. `.firebaserc` selects this project by default.

Manage the live sign-in providers and Google support address in Firebase Console. The committed `firebase.json` omits provider settings so a normal deploy leaves them alone. The original Auth configuration is preserved on the owner's machine in the ignored `firebase.auth.local.json` file. Use that configuration with `--config firebase.auth.local.json --only auth` only when intentionally deploying those provider settings.

Storage and Cloud Functions are not deployed, and this project has not been linked to billing. Authentication, Firestore and Firebase Hosting serve the current free design. The canonical app requires working internet and a validated server library before showing study routes. Cached content or missing Firebase setup does not open offline guest study. Refer to [QA_STATUS.md](docs/QA_STATUS.md) for recorded live/device checks; configured services do not imply every integration has passed.

## Internet-required Firestore library

Normal `main` uses `seedStarter: false` and `requireInternet: true`. A fresh HTTPS check of `https://michi-japan-prep-20261013.web.app/connectivity.json` and a complete Firestore server library are required before access. The Hosting health endpoint was deployed on Oct 13. Network-interface loss closes access immediately; 15-second periodic HTTPS checks detect Wi-Fi without internet with bounded timeouts. Reconnect/resume/Retry recheck availability. See [INTERNET_REQUIRED.md](docs/INTERNET_REQUIRED.md).

`online_library/current` is the published manifest; `online_library_pages/{revision-page}` holds immutable checksummed payloads. The learner uses `Source.server`, bounded page reads, SHA-256/schema/answer validation and transactional SQLite import. SQLite retains integrity, personal records and saved sessions, but does not authorize offline study. Compatible additions apply atomically only when every active question is exactly unchanged. Changed, missing or malformed active questions defer the update, and saved session JSON is never rewritten. Future published revisions reach phones through **Question library → Refresh questions**, startup or reconnect without replacing the APK.

The 300 original pilot questions are published as revision 2. [Publication](docs/online-library-publication.json) and [anonymous server verification](docs/online-library-server-verification.json) record nine complete pages, 300 unique questions, four explanation languages, 22 lessons, 48 vocabulary cards and 20 kanji cards. Independent educator/translation review is still required; pilot publication does not imply academic approval. The owner-side publisher uses private Application Default Credentials outside the app. Validate future updates before publishing:

```powershell
node tools/publish-online-library.cjs --project michi-japan-prep-20261013 --revision 2 --extra assets/content/expanded-jlpt.json --extra assets/content/expanded-workplace.json --require-question-count 300 --validate-only
```

After completing item review and validating the exact source, the trusted owner can publish using the same arguments without `--validate-only`. Use an integer revision newer than the current pointer; immutable revisions cannot be replaced. The tool writes all complete pages before advancing the manifest and retains explicit original-pilot/academic-review-required notices. It does not grant administrator claims, create Storage resources or change billing. Structural checks do not substitute for independent educational review. Do not embed owner credentials, App Check debug tokens, QA passwords or real learner identities in source.

## Historical Google sign-in update

The real project's Google Authentication provider was enabled through the authenticated owner CLI. The exact certificate used for the Android debug pilot has both SHA-1 and SHA-256 registered. Refreshed SDK client configuration was checked for a matching Android OAuth client (`client_type: 1`) and web/server OAuth client (`client_type: 3`). Register the owner release certificate separately before building for store distribution; a debug certificate registration does not cover a different signing key.

The app's **Sign in with Google** button lets the user choose a Google account on the phone. It uses basic profile access and requires no Michi password; email/password sign-in remains available. The new **`1.0.0+3`** normal-app build installed and cold-launched on Samsung, and the user completed the native account chooser. **Google login and initial study preference sync passed**: Profile displayed the authenticated account, Sign out and online status without Retry sync; server verification confirmed an enabled Google-provider Firebase account and Firestore goal/language/level/exam settings. The full host suite passed **65/65**, including five Google tests, and analysis found no issues. The earlier `1.0.0+2` live email/Firestore upload/restore result remains separate evidence; it does not establish practice uploads or two-phone restore through this user's Google account. The actual iOS client ID and reversed callback scheme have been added and validated against the native plist, but no iOS build/device check has run on Windows. See [GOOGLE_SIGN_IN.md](docs/GOOGLE_SIGN_IN.md) and [the Google pilot receipt](docs/android-google-verification.json).

Google sign-in uses the existing free Authentication/Firestore setup. It does not enable Storage, Functions, paid services or billing. Debug App Check registration remains installation-specific and separate from the Google OAuth signing-certificate registration; keep its token private.

## Current free setup and optional full backend

`FirebaseGateway.trustedFunctionsEnabled` reads `MICHI_ENABLE_CLOUD_FUNCTIONS`, defaulting to **false**. Trusted callable functions fail locally with “This feature is not available yet.” while this flag is false. The signed-in Profile disables account deletion and its direct route shows an unavailable message without requesting a password. This also gates callable package publication and announcement dispatch. Server-generated rankings have no deployed scoring function in this setup. Storage-based package downloads/publication are not available until Storage is deployed. The separate Firestore library above does not depend on those optional services.

Keep the flag omitted for the current free application. The remaining sections document setup for another project and the optional full backend. Cloud Functions deployment requires a billing-enabled project; enable billing only after a separate owner decision. After the secure backend is actually deployed, build with:

```powershell
flutter build apk --release --no-tree-shake-icons --dart-define=MICHI_ENABLE_CLOUD_FUNCTIONS=true
```

The flag does not deploy resources or weaken any protection. Keep App Check enforcement on trusted callables, recent authentication for deletion, owner claims/allowlisting for administrative actions, and the supplied Firestore/Storage rules. Do not substitute direct client deletion of account data for the trusted recursive-deletion function.

## 1. Create the project and applications

1. Create or select a Firebase project in [Firebase Console](https://console.firebase.google.com/). Choose your Firestore/Storage region deliberately before creating these resources. The supplied Cloud Functions deploy to `asia-northeast1` (Tokyo); change both the Functions region and `FirebaseGateway.functions` together if choosing another region.
2. Register Android with the application ID in `android/app/build.gradle.kts` (the starter uses `app.michiprep.michi`). Register iOS with the bundle ID configured in Xcode (also `app.michiprep.michi`). Use your own release identifiers before store submission.
3. Download Android configuration to **`android/app/google-services.json`**. Download Apple configuration to **`ios/Runner/GoogleService-Info.plist`**, and add it to the Runner target in Xcode. These are Firebase client configuration files, not Admin SDK credentials.
4. Register a Firebase web app for the `/admin` Flutter web dashboard. Add the Hosting domain, development `localhost`, and your own domain to Authentication's authorized domains.
5. Enable **Authentication → Sign-in method → Email/Password** and **Google** as needed. Google is already enabled in the active Michi project; register the actual Android signing fingerprints and refresh SDK configuration. Keep password policy and email enumeration protection for email accounts. The application supports Google sign-in plus email sign-in, registration, email verification and password reset. Reauthentication/deletion belongs to the optional full backend and is disabled in the current free setup.
6. Create Firestore in production mode for sign-in and study sync. For an owner-authorized full backend, also create the default Storage bucket and copy its **exact** bucket name, including `.firebasestorage.app` or `.appspot.com` as applicable. Storage/Functions deployment can require billing; these resources are outside the current free setup.

## 2. Connect native mobile registrations and the web dashboard

For Android and iOS, the gateway calls `Firebase.initializeApp()` when no Firebase Dart defines are supplied. The native SDK reads your registered application's `android/app/google-services.json` or `ios/Runner/GoogleService-Info.plist`. Adding the Android file must also activate the Google Services Gradle plugin; the supplied Gradle configuration does so conditionally when that file exists. Add the Apple file to the Runner target in Xcode. Rebuild after adding either file; copying it onto an already installed app does not connect the app.

With those actual files installed, native builds need **no Firebase Dart defines**:

```powershell
flutter run -d YOUR_ANDROID_DEVICE_ID
flutter build apk --release
flutter build appbundle --release
```

The app does not require a generated `firebase_options.dart`. Complete Dart defines remain an optional alternative for client initialization, and are required for the web app. If using defines on mobile, retain native registration files for platform integrations such as Messaging and Crashlytics. Use a separate local JSON file per platform because Firebase app IDs differ. A partial set is rejected instead of silently falling back to a different native project. Missing native resources or a missing SDK plugin leave the canonical app on the unavailable/setup screen; they do not grant offline guest study.

Do not include an Admin SDK private key in any Dart define, repository or mobile build. These client identifiers are not administrative secrets, but they must match your actual registered apps.

Example **`work/firebase.android.json`** outside the deliverable source:

```json
{
  "FIREBASE_API_KEY": "COPY_FROM_YOUR_FIREBASE_APP",
  "FIREBASE_APP_ID": "COPY_ANDROID_APP_ID",
  "FIREBASE_PROJECT_ID": "YOUR_PROJECT_ID",
  "FIREBASE_MESSAGING_SENDER_ID": "YOUR_SENDER_ID",
  "FIREBASE_STORAGE_BUCKET": "YOUR_EXACT_BUCKET_NAME"
}
```

For iOS, use the iOS app ID and also supply `FIREBASE_IOS_BUNDLE_ID`. For web, use the web app ID and include `FIREBASE_AUTH_DOMAIN` and `FIREBASE_RECAPTCHA_SITE_KEY`.

```powershell
flutter run --dart-define-from-file=C:/path/to/firebase.android.json
flutter build appbundle --release --dart-define-from-file=C:/path/to/firebase.android.json
flutter build web --release --dart-define-from-file=C:/path/to/firebase.web.json
```

For web, a complete configuration and real reCAPTCHA site key are required. The canonical internet-required app blocks access when configuration is incomplete. A successfully initialized Firebase SDK means the app is configured; the fresh connectivity check and server library must also succeed before study routes open.

## 3. Activate App Check

Register Android **Play Integrity**, Apple **App Attest with Device Check fallback**, and web **reCAPTCHA v3** in Firebase App Check. The gateway activates these actual providers. Register signing fingerprints and Apple capabilities as required by your app registrations. Web initialization requires the real reCAPTCHA site key.

Enable enforcement for Firestore, Storage and Authentication where available after checking registered-app metrics. All supplied callable Functions already set `enforceAppCheck: true`. App Check is an additional abuse barrier; Firebase rules still enforce authorization.

For emulator or direct-install development, the native debug provider is available only through an explicit flag **and** a Flutter debug build:

```powershell
flutter run -d YOUR_DEVICE_ID --debug --dart-define=FIREBASE_APP_CHECK_DEBUG=true
```

Use an isolated development Firebase project. Run once, obtain the generated App Check debug token privately from Android device logs or the Xcode console, then add it to **App Check → your registered Android/iOS app → Manage debug tokens** in Firebase Console. On Apple devices enable `-FIRDebugEnabled` in the development Xcode scheme if needed to view the token. The token is not a value to paste into this app or a public configuration file.

The flag is ignored in **profile/release builds** and on the web. Those builds use production providers. The code does not bypass backend App Check enforcement, include a shared debug token, or claim successful attestation when setup is incomplete. See Firebase's [Flutter App Check debug-provider workflow](https://firebase.google.com/docs/app-check/flutter/debug-provider). Revoke development tokens before releasing or if they are exposed.

## 4. Deploy the secure backend (optional full setup)

The current project uses Authentication, Firestore and the Hosting connectivity endpoint. Do not run the full deployment below for that free setup. Once the owner has separately authorized a billing-enabled full backend, install Node.js 22 (the deployed Functions runtime), Firebase CLI, and a JDK 21+ for emulator tests. Run from the app directory:

```powershell
cd firebase/functions
npm ci
npm test
cd ../..
cd firebase
npm ci
npm test
cd ..
npx --prefix firebase firebase login
npx --prefix firebase firebase use --add
npx --prefix firebase firebase deploy --project YOUR_PROJECT_ID --only firestore:rules,firestore:indexes,storage,functions
```

If `npx --prefix` does not find the local CLI in your shell, invoke `firebase/node_modules/.bin/firebase.cmd` from the app directory on Windows, or install `firebase-tools` globally. `firebase.json` references the supplied rules, indexes and `firebase/functions` source. The Storage rules read Firestore publication/admin documents; accept Firebase's prompt to grant the Storage rules service permission to read Firestore.

Deployment creates:

- `publishPackage`: owner-approved, App Check protected, bounded gzip/JSON validation and SHA-256 publication.
- `setPackagePublication`: publish/unpublish a previously validated manifest.
- `deleteMyAccount`: recent-authenticated, recursive deletion of user data, notes, bookmarks, exam history, device registrations, reports, leaderboard entries and their daily score records, subscriptions and user Storage files, then Firebase Authentication deletion.
- `sendAnnouncement`: dispatch a published announcement once per consent category to registered devices that opted in.
- `scoreStudyActivity`: server-generated ranking with distinct-question limits, a 200-point daily cap and 1,400-point weekly cap.

## 5. Bootstrap the first administrator and metadata

Create your owner account through the app's registration screen or Firebase Authentication, then copy its UID. Give the trusted bootstrap tool credentials using Application Default Credentials or a private service-account JSON stored **outside** this application. The tool uses Firebase Admin SDK and must be run by the project owner.

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS='C:/private/firebase-admin-service-account.json'
node tools/seed-firebase.cjs --project YOUR_PROJECT_ID --admin OWNER_UID --catalog --starter-drafts
```

This script creates the owner's custom `admin` claim **and** enabled `admins/{uid}` document, seeds official-source references, three starter SSW fields and exam configurations where absent, and puts the original starter questions into the review queue. It preserves existing owner edits. It does not invent exam schedules or silently certify the starter's academic quality.

Sign out and sign back in so Authentication refreshes the custom claim. Open **`/admin`** in the web application (with hash routing, `/#/admin`). Normal learner accounts receive **Access Denied**. Revocation requires the trusted tool:

```powershell
node tools/seed-firebase.cjs --project YOUR_PROJECT_ID --revoke OWNER_UID
```

## 6. Optional Storage package workflow (not the active Firestore library)

This optional full-backend workflow requires separately deployed Storage/Functions. It is distinct from the active free Firestore library described above and is not currently available.

In `/admin`:

1. Create/edit/import original questions. The automatic validator checks field types, options, answers, duplicate content, media and copyright fields before advanced review states.
2. Have educators complete language and academic review, then mark questions approved.
3. Select **Export approved pack**. This exports approved questions with public publication flags; draft exports keep their review state.
4. Open **Content packages**, choose the exported JSON, set a stable package ID/title and version `1`, then select **Validate & publish**.
5. The client uploads only to its admin-owned private staging path. The trusted function validates again, writes an immutable Storage object, and atomically commits a public manifest and release record. Validation failures leave current content intact.
6. In the learner Downloads screen, fetch the manifest, download, verify the compressed SHA-256 and validate the questions. The app downloads every distinct remote `media/...` audio/image asset into the persistent cache before importing the questions transactionally. A missing asset or failed download leaves the previous installed package in place. Update releases increment the version.

Alternatively the owner can publish an already-reviewed package with the same server validator:

```powershell
node tools/seed-firebase.cjs --project YOUR_PROJECT_ID --package C:/reviewed/n5.json --package-id jlpt-n5-vocabulary --title 'JLPT N5 vocabulary' --version 1 --exam jlpt --level N5 --bucket YOUR_EXACT_BUCKET_NAME
```

Each package is bounded to **32 MB compressed, 96 MB expanded and 20,000 questions**. A library of 100,000+ questions consists of multiple packages. Restricted and external-link-only playable content cannot be published. Uploaded media must be original or appropriately licensed; upload trusted audio/images under `media/{packageId}/...` with the Admin SDK or Firebase Console. The supplied rules forbid client media publication.

The optional media cache is bounded to **32 MB per asset**, **192 MB per package**, and a shared **256 MB least-recently-used cache** on the device. Audio/images from older packs can be evicted as more media is used or downloaded; their questions remain installed and the media can be fetched again online. The canonical app still blocks study whenever internet/service access is unavailable. Progress reserves 65% for the question package, 30% for media and 5% for the final import. Installed package media metadata records the completed cache operation; it is not a permanent promise that every older asset stays cached.

## 7. Remote timing, notifications and diagnostics

The admin Exams editor manages `exam_configs`. JLPT timings are starter guidance with linked sources, not a guarantee of current official structure. Add verified question counts/categories to configure complete mocks. Remote Config optionally overrides exam config fields using parameter **`exam_timing_json`**, a JSON object keyed by exam-config ID, for example `{"jlpt-n5":{"sections":[...]}}`. Configure authoring validation before publishing; invalid JSON falls back to the existing exam config.

For FCM on Android, ensure Google Play services and notification permission on Android 13+. On iOS enable Push Notifications and Background Modes → Remote notifications, and upload the APNs authentication key in Firebase Console. Cloud notification preferences are independent for content, exams and study. The client requests permission after opt-in and stores consented device categories; disabling all categories removes the registration. No message is sent simply because the app is opened.

Web push requires Firebase's web messaging service worker and a VAPID key for your registered web application; these project-specific integrations are not supplied by the guest build. The web dashboard can dispatch notifications to configured mobile clients without web push registration.

Analytics and Crashlytics collection are off by default and follow the diagnostics preference. Android Crashlytics Gradle configuration is included; Apple builds need the Firebase Crashlytics upload-symbols run script from the FlutterFire documentation in Xcode. The gateway logs only allowlisted event names and categorical/numeric parameters. It never logs notes, report text, passwords or emails. Verify a test event and a controlled crash in your development project before release.

Account changes wait for active sync/local merges and preference writes. Logout removes personal local study records, profile preferences, pending profile writes, sync cursors and notification opt-ins while retaining educational downloads/media. **Unsynced local activity is discarded on logout**; sync successfully first when you want that activity available after signing in again. Signing into another account cannot reuse the previous account's notes or pending activity. Guest study can migrate into the first account connected from that guest session. Device deregistration and token deletion are attempted during logout; if offline, server-side cleanup can require a later network connection. Cloud preference values are allowlisted and type checked in both the gateway and Firestore rules.

## 8. Host the admin web dashboard

```powershell
flutter build web --release --dart-define-from-file=C:/path/to/firebase.web.json
npx --prefix firebase firebase deploy --project YOUR_PROJECT_ID --only hosting
```

Hosting's SPA rewrite can serve the Flutter application and secured admin route. The current mobile app also uses Hosting for its required connectivity endpoint, so preserve `connectivity.json` and its no-cache behavior when deploying a dashboard. Do not add Admin SDK credentials or broad public-write rules to make dashboard setup easier.

## Historical results and verification still required

Current `1.0.0+4` publication/server readback, analysis (no issues), **87/87** host tests, **12/12** rule emulator tests, rules deployment and Samsung build/install/offline/reconnect checks passed. The phone showed 300 questions and retained its Google account and saved-session Resume card; checked app logs contained no errors. Wi-Fi/mobile switches were restored to their original enabled state. [Current receipt](docs/android-internet-required-verification.json) · [Offline/reconnect receipt](docs/android-internet-required-device.json). Google login and initial Firestore preferences passed historically on Oct 13. Practice uploads/restore through the real Google account, iOS builds, production attestation, APNs/FCM, two-phone sync and Crashlytics ingestion require separate checks. Storage packages, trusted deletion, announcements and rankings remain unavailable in the free setup. See [QA_STATUS.md](docs/QA_STATUS.md), `SECURITY.md` and the release checklist.

Firebase references: [Flutter setup](https://firebase.google.com/docs/flutter/setup), [callable functions](https://firebase.google.com/docs/functions/callable), [App Check enforcement](https://firebase.google.com/docs/app-check/cloud-functions), [security rules testing](https://firebase.google.com/docs/rules/unit-tests), [Cloud Messaging for Flutter](https://firebase.google.com/docs/cloud-messaging/flutter/client).
