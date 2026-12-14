# AC Repairing Academy

The Android app uses the existing Firebase project and email/password accounts. It has a published course catalogue, private lessons and notes, enrolments, learning progress, announcements, and a separate administrator dashboard.

## Local development

Run `flutter pub get`, `flutter analyze`, and `flutter test` with a writable Flutter SDK and package cache. Run on an Android device or emulator using an approved test Firebase project. `ACADEMY_API_URL` can override the HTTPS endpoint in a test build. `ACADEMY_SUPPORT_EMAIL` sets the contact shown in the app.

The original source checkpoint is `academy-source-backup-20261211-191447.zip`. Its Android app and Gradle entries are relative to the archive root. It contains local project files and assets, with generated caches and build output excluded.

## Firebase rollout

These rules and functions are proposed release files. Before deploying, export the current rules and back up Firestore and Authentication using approved procedures. Compare the proposed rules with the deployed rules, merge any other application paths the Firebase project serves, and test the resulting rules in an isolated project. The supplied Storage rules deny direct client access. If the project shares a bucket with other applications, preserve their authorized paths when merging.

| Firestore path | Purpose |
| --- | --- |
| `users/{uid}` | Server-controlled role and account access flag |
| `courses/{courseId}` | Catalogue title, description, duration, lesson count, thumbnail, display order, publication and activity |
| `courses/{courseId}/lessons/{lessonId}` | Lesson metadata, private media key, publication and preview settings |
| `courses/{courseId}/notes/{noteId}` | PDF metadata, course association, optional lesson ID, private media key |
| `users/{uid}/enrollments/{courseId}` | Course assignment and optional expiry timestamp |
| `users/{uid}/progress/{progressId}` | Resume position and completion written by the backend for the current user |
| `announcements/{announcementId}` | Published or draft announcement |

Use the existing project and document IDs when preparing the production rollout. Administrator records use `role: "admin"`. Existing capitalization and surrounding whitespace are accepted. Students without Firestore profile documents can keep their existing Auth accounts. Only existing administrators can access the student roster, which is read from Firebase Authentication on the backend.

Legacy course documents may lack `published` and `active`. Review each existing course and explicitly set both flags before expecting it to appear in the student catalogue. Preserve current metadata, IDs and access assignments during any migration. The production rollout needs separately approved changes for any legacy data migration, including any mapping from prior enrolment records to the paths above. Course deletion in the app archives the course and removes it from the catalogue while retaining its content and history.

For the backend, use Node.js 22 and run `npm ci` under `functions/`. Configure its runtime service account with narrowly scoped permissions for Auth user lookup and updates, Firestore operations, private object reads, and signed-URL signing. Use managed runtime credentials. Keep signing keys, service-account keys and video-signer credentials out of this workspace and the Android client.

### Protected media

- Place videos and PDFs in private storage under `videos/` and `notes/`. Configure `PRIVATE_MEDIA_BUCKET` for the backend, then enter those object keys in the admin dashboard. Assign a public HTTPS image URL for the course thumbnail.
- For external video hosting, configure an HTTPS `VIDEO_SIGNER_URL`, the exact permitted `VIDEO_PLAYBACK_HOST`, and an injected `VIDEO_SIGNER_TOKEN` secret. The signer receives authenticated requests with `{key, expiresAt}` and must return `{url, expiresAt}` with the same or an earlier expiry. Have the provider enforce expiry on manifests, segments, and subsequent range requests as appropriate.
- The backend verifies the Firebase ID token, account activity, course visibility, enrolment expiry and lesson publication before issuing media URLs. Signed links are bearer URLs. Someone who obtains one can use it until it expires. Revoking access blocks issuance of new links. It may take until expiry for existing URLs, buffers and connections to lose access. The app includes only the original public demo video.
- PDFs open in the Android viewer using private temporary cache files and do not present a download action. Cache files are removed when the viewer closes or when the app next starts after a crash. Private bucket objects should have no public access and no permanent Firebase download tokens.

### App Check

The backend has an optional App Check verification setting. Keep `REQUIRE_APP_CHECK` off until the Android client sends valid Play Integrity App Check tokens and the release app is registered in Firebase. Review metrics in a staging project before enabling enforcement for the backend, Firestore, or Storage. Authentication and enrolment checks remain required with App Check.

## Android release

Configure `ACADEMY_KEYSTORE_FILE`, `ACADEMY_KEYSTORE_PASSWORD`, `ACADEMY_KEY_ALIAS`, and `ACADEMY_KEY_PASSWORD` in approved build secrets. Without those values the release has no signing configuration. Build an obfuscated release with:

```powershell
flutter build appbundle --release --obfuscate --split-debug-info=build/academy-symbols
```

Retain the symbol files privately for crash symbolication. Verify the signed artifact and run Android screenshot and screen-recording tests on the release build. `FLAG_SECURE` is set in the main activity, HTTPS is required, and only Internet permission is explicitly needed by the new features. Screen protection and obfuscation cannot stop external cameras, compromised devices, or determined reverse engineering.

## Pre-release verification

- Test student registration, restored sign-in, password reset, sign-out, and active/inactive transitions with the intended rules.
- Confirm a student cannot read another account, edit roles, read draft course records, or write courses. Verify direct private-object access fails. Verify unassigned and expired students cannot request protected video or PDFs and that a published preview remains accessible.
- Verify admin course edits update the student catalogue, archived courses disappear, and assigned courses, expiry, progress, PDF rendering, video resume and announcements work on physical Android hardware.
- Run Firestore and Storage rules tests against the exact rules merged for the existing project. Test App Check and production media signing in staging before release.

The local Firestore authorization suite uses a demo project:

```powershell
firebase emulators:exec --only auth,firestore,storage --project demo-academy "node --test functions/firestore.emulator.test.js"
```
