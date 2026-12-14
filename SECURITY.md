# Michi security model

## Identity and authorization

Guest study uses the local educational database. Cloud personal records require Firebase Authentication. Email/password accounts support verification, reset and recent reauthentication for deletion. No password or Admin SDK key is stored by the application.

Administrator access requires **both** an Authentication custom claim `admin: true` and an enabled `admins/{uid}` record. Only project-owner tools using Firebase Admin SDK can create or revoke this authorization. Learners cannot self-assign either authority through Firestore. Navigating directly to `/admin` does not grant permissions. The dashboard verifies access against the server; Firestore, Storage and callable Functions independently enforce it. Revoking the allowlist immediately blocks subsequent privileged reads/writes even while a cached claim exists.

## Firestore boundaries

- Published exam configurations, source references, announcements, SSW fields, schedules and manifests are readable publicly. Queries must constrain `isPublished == true` for learners.
- User profiles and the progress/bookmarks/notes/history/packages/device subcollections belong to their UID. Other users cannot read them. Administrators may read a profile for support but cannot read another user's private notes/progress through client rules.
- Profile keys are allowlisted; `admin`, billing status and arbitrary privileged fields cannot be written. Server timestamps must equal the request time.
- Progress is append-only with immutable payloads. Retries use stable IDs and produce no additional activity record. Mutable notes/bookmarks retain tombstones and compare client timestamps during sync. The durable local queue is acknowledged only after a confirmed cloud write or conflict merge.
- Leaderboard and subscription documents are never writable by a mobile/web client. The initial app has no purchase implementation; premium status is not inferred from a local flag.
- Reports are authenticated, length-bounded and limited to known reason/status values. Learners cannot impersonate another reporter or mark their own report resolved.
- All unlisted paths are denied. Release/audit/notification-dispatch server records are private.

Sync fetches changed data in bounded 200-document pages using a timestamp cursor and a one-second overlap to avoid boundary losses. The queue is drained in bounded batches. Client timestamps affect personal conflict selection only; they do not establish authoritative billing, permissions or unlimited ranking points. Account transitions, sync/local merges and preference writes share a serial queue, so logout waits for an active merge before clearing personal records. Failed cloud operations do not disable the queue. Switching authenticated accounts clears the previous account's local private records before merging the next account; logout also clears private profile values, cursors, pending profile writes and notification opt-ins. Guest-to-first-account migration retains guest study. Remote preferences have the same allowlisted types as device settings; corrupt values cannot silently replace a boolean with a string or nested map.

## Storage and publication

Learners can read a package only when its Firestore manifest is published and its version matches the current release. Large question banks are downloaded once and served from the local database, rather than creating a Firestore read on each question view. Staging is private to the approved uploading administrator and capped at 32 MB. Clients cannot write to published package/media paths.

Publication runs in an App Check protected callable. It checks owner approval, bounds the compressed and expanded data, parses JSON, validates canonical question fields, stable IDs, duplicate content, options/answers, explanations, media paths, supported exams/types and review/copyright status, computes SHA-256 over the actual compressed bytes and writes an immutable object. The final transaction rejects a competing newer version. Manifest versions cannot be downgraded through the client. A rejected upload does not change the current release; an interrupted publication can leave a private staging or unreferenced immutable object for owner cleanup.

`restricted` and `external-link-only` questions are not accepted as playable content. Licensed questions require a license/source reference. Automated schema validation does **not** prove Japanese linguistic accuracy or legal ownership; educators and the content owner must verify these before marking academic approval. Starter questions retain a starter-review label until reviewed. No tool silently turns the starter into approved content.

The learner verifies both file size and compressed SHA-256, then validates the question schema before media downloads and a bounded, transactional import. Corrupt downloads preserve installed content. Every distinct remote `media/...` question asset is cached before the question package replaces its previous version. Assets are capped at 32 MB each and 192 MB per package; a missing/oversized/failed asset prevents package import. The shared persistent media cache is limited to 256 MB and evicts the oldest accessed assets; previously installed questions remain usable, while evicted audio/images need another online fetch. Media paths belong to packaged assets or trusted Firebase Storage media. Never add public write permission or Firebase download tokens to private staging files.

## Account deletion

The user supplies their password to Firebase reauthentication, refreshes the ID token and calls `deleteMyAccount`. The server requires an authentication age of at most five minutes and valid App Check. The caller cannot nominate another UID or collection path. An enabled administrator must transfer/revoke administrative access first.

Deletion recursively removes the complete user document/subcollection tree, reports, leaderboard entries **including daily scoring subcollections**, subscription document and user Storage prefix, then deletes Authentication. A failure before Auth deletion leaves the account available for retry. Deletion spans services and is not a cross-service transaction; retry is deliberately idempotent. After confirmed deletion the app clears personal local data, sync cursors and notification/device preferences while retaining educational downloads. Administrators must disclose any infrastructure backups and retention policy they configure separately.

## Notifications and privacy

FCM delivery targets server-read device registration documents with explicit consent for `content`, `exam` or `study`. All categories can be disabled. Device deregistration and token deletion are attempted during logout/opt-out, and account deletion removes registrations on the server. The token refresh listener is detached; queued token writes remain tied to the UID that opted in and cannot attach to another account. Offline logout still closes the local account; server-side device cleanup can require network access. Notification dispatches have an idempotency record to prevent repeated delivery of the same announcement/topic. If delivery fails after reservation, inspect the server record; issue a new reviewed announcement rather than blindly retrying a reserved dispatch.

Analytics and Crashlytics collection default to disabled and honor the diagnostics switch. Allowlisted analytics parameters exclude free text and personal identifiers. The app requests no contacts, location, SMS or call permissions. Avoid including personal data in future custom logs, notification text or package content.

## Abuse resistance and limits

App Check uses production attestation providers and every callable enforces it. An explicit `FIREBASE_APP_CHECK_DEBUG=true` can select native debug providers only in a Flutter debug build; profile/release/web builds ignore this flag. No debug token is embedded and enforcement is never weakened. The project owner registers private per-device development tokens in their development Firebase project. Configure production app registrations, project enforcement and authorized domains before release. Authentication, UID isolation, immutable releases, schema/length/size bounds, deny-by-default rules and administrator approval form separate boundaries.

Server ranking accepts only question IDs in a private, server-maintained membership index belonging to a currently published package. It uses distinct IDs, at most 40 scored questions per day (200 points) and 1,400 points per week. Invented IDs, direct numeric leaderboard writes and repeated progress triggers award no points. The publication transaction updates all 256 bounded hash buckets for the package, preventing removed questions from remaining eligible. Bundled questions earn personal local XP but do not earn cloud ranking until an academically reviewed package is actually published. Ranking is a study motivation feature, not proof of learning, identity or proctored examination performance. Client activity can still be automated; do not attach prizes, payments or employment decisions to these scores. Further production abuse controls can add server-issued sessions and per-account write rate limits as the audience grows. Cloud ranking has additional server reads/writes per synced activity; monitor that optional feature's cost.

Apply Cloud Functions/Firebase budget alerts, console access controls and least-privilege service-account policies. Secure bootstrap credentials outside this source. Client Firebase API keys identify a project and are not administrative secrets; restrict them to appropriate applications/services. Never distribute a service-account private key in an APK, website or downloadable content package.

## Automated verification

`firebase/functions` tests cover publication copyright/review gates, duplicate IDs, invalid answers, fill/ordering semantics, corrupt gzip/checksums, capped distinct scoring, unauthorized callable access and stale authentication for deletion. `firebase/test/rules.test.js` runs against actual Firestore/Storage emulators and covers guest publication reads, unauthorized admin access, dual administrator authority, cross-account isolation, progress immutability, forged privileged fields, reports, restricted drafts and immutable/admin-owned Storage writes.

Run:

```powershell
cd firebase/functions
npm ci
npm test
npm audit --omit=dev
cd ../..
cd firebase
npm ci
npm test
```

The deployed Functions dependencies were audited with no reported vulnerabilities after a compatible transitive `uuid` override. Firebase CLI/security-test tooling is development-only and may carry upstream advisories; re-audit the tooling before running it on untrusted input. Java 21+ is required by the current Firebase emulator CLI. Live App Check attestation, actual deployed authorization and complete account cleanup still require your configured Firebase project and physical mobile devices. Passing emulator tests is not evidence of successful production deployment.
