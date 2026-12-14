# Google sign-in in Michi

Status **2026-10-13, Asia/Tokyo**: **Google login and initial study preference sync passed** on Samsung against **`michi-japan-prep-20261013`**. Pilot **`1.0.0+3`** built, installed and cold-launched successfully; the user completed the native **Choose an account** screen. Profile showed the connected account, Sign out and “Online · project connected” without Retry sync. No personal account identity is included in this documentation.

## On your phone

1. Open **Michi → Profile → Connect your account** in the Google-enabled pilot.
2. Tap **Sign in with Google**.
3. Choose the Google account you want to use in the phone's account chooser. Complete any checks shown by Google on your device.
4. After sign-in succeeds, your account appears in Profile and the app can synchronize study activity through Firestore.

You do not create or enter a Michi password for Google sign-in. The email/password option remains available. Only basic profile access is requested. Use Cancel in the account chooser if you do not want to connect an account.

## Configuration already prepared

- Google Authentication provider enabled in `michi-japan-prep-20261013` through the authenticated owner CLI.
- Android package/iOS bundle **`app.michiprep.michi`**.
- SHA-1 and SHA-256 of the actual Android debug signing certificate registered.
- Refreshed native client configuration; Android OAuth client type `1`, certificate match and web/server client type `3` validated.
- iOS client ID and reversed callback URL scheme added and validated against the real native plist; Windows has not built or tested an iPhone app.

The client files contain public application identifiers rather than Admin SDK credentials. A different release signing certificate requires its own Firebase fingerprint registration and refreshed client configuration. Debug-phone App Check tokens are a separate, installation-specific registration; keep them private and register each additional test installation with the owner. Do not put tokens or temporary test passwords into source files, APKs or screenshots.

## Verification and service limits

The current [Google pilot receipt](android-google-verification.json) records **`1.0.0+3`**, normal `lib/main.dart`, arm64/debug signing, successful installation and cold launch with Home retained. The app's Google button was visible/enabled and opened `com.google.android.gms/.auth.api.credentials.assistedsignin.ui.GoogleSignInActivity`. The [sign-in screenshot](screenshots/android-google-signin.png) shows the app's empty email/password screen; the account chooser's personal names/emails are not included. The full host suite passed **65/65**, including five focused Google tests, and analysis found no issues.

After the user selected an account, the app displayed the authenticated Profile and online status. Read-only server verification confirmed a newly created, enabled Firebase account with the **`google.com`** provider and verified email, plus its Firestore user document and persisted **goal, language, level and exam** settings. An app-only force-stop and cold reopen retained Home and the authenticated Profile; guest connection controls were absent. Captured app-process logs contained no checked Flutter/fatal/unhandled errors, including after reopen. This establishes Google Authentication, initial study preference sync and signed-in session persistence; it does not establish two-phone restore or actual practice uploads through this account.

`Michi-Android.apk` and `Michi-Android-Online-Test.apk` are the same **123,494,760-byte (117.8 MiB)** APK, SHA-256 `51FC5A3C1F433160A0E80DEA4CD3C60C44A8FF786B60F074A8A6E39B6BB6AB36`. Archive integrity and absence of the disposable test password were checked. This is a debug-device pilot rather than a store release.

The earlier `1.0.0+2` Samsung test passed real email/password sign-in, Firestore upload/restore and selected authorization checks. Its [live receipt](live-cloud-results.json) and [normal-app receipt](android-online-verification.json) document that historical scope separately from the current Google login/initial-preference result. The user's account name, email, UID, credentials and account-chooser screenshots are excluded from the source deliverable.

The owner retains **free sign-in and sync**. Billing remains disabled; Storage and Cloud Functions are not deployed. Account deletion, trusted package publication, server-generated rankings and announcement/push delivery remain unavailable. Google sign-in does not activate these services. Production App Check attestation, owner store signing, additional phones and iOS still need separate verification. See [LIVE_ONLINE_STATUS.md](LIVE_ONLINE_STATUS.md) and [FIREBASE_SETUP.md](../FIREBASE_SETUP.md).
