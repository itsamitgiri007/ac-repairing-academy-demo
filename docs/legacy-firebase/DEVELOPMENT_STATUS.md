# AC Repairing Academy Android MVP status

## Stabilization

- Home shows the verified account role, wraps the headline normally and has no notification bell.
- My Courses, Home and Study Notes use one enrolment-filtered catalogue. Student lesson totals count published lesson records. Administrator totals count all lesson records. The course editor no longer writes a manual lesson count. Lesson changes refresh catalogue counts.
- The five dashboard totals open course management, a course picker for lesson management, or the existing student list filtered by account status.
- Course creation writes Boolean publication and activity flags. Existing publication controls and course archiving are retained.
- Assignment, removal and reassignment use Firestore. Reassignment updates the existing document and preserves unrelated legacy fields. The client does not make legacy Cloud Functions requests. The original server code remains under functions/.
- Normal screens show names and titles instead of internal IDs. PDF editors link notes to a named lesson or the whole course.

## Verification

- The owner reported earlier physical-device passes for both roles, dashboard, course and media management, student assignment, video and PDF viewing, and screenshot protection. The stabilized build still needs its own physical-device pass.
- Firebase Auth and Firestore emulator tests used demo-academy. They exercised administrator-only operations, blocked student role escalation, published lesson counting, linked-note queries, removal, expiry, inactive enrolment, reassignment with legacy metadata preserved, and deletion of isolated lesson and note records.
- Flutter dependency resolution succeeded. Flutter analysis reported zero errors or warnings and one informational Material import deprecation. Eleven Flutter tests and eight Node checks passed, including the Auth and Firestore emulator integration test.
- Gradle assembled a fresh debug APK at `build/app/outputs/flutter-apk/app-debug.apk`. Its SHA-256 is `2C46584FE34B82763C2D06E70BECD1BF322027489F94D05CDF09124D9C23FA31`. Android signature verification passed with the same debug certificate as the previous APK. The packaged Flutter kernel matches the fresh compile, and the APK includes arm64-v8a, armeabi-v7a and x86_64 engines. Temporary writable SDK and Android plugin copies were used for this build.
- No rules were deployed, no live data was modified, no billing was activated, and no Functions or Storage setup is required.

## Rollout and limitations

See [FIREBASE_SETUP.md](FIREBASE_SETUP.md) for manual configuration. The app uses the Spark plan and Firestore profiles for the student roster. A student becomes visible in that roster after a profile exists. Firestore protects media records. Bundled samples and reusable public links are suitable for demonstration material only. Files already opened or buffered cannot be recalled. The application retains Android FLAG_SECURE.

The pre-change source backup is academy-stabilization-source-20261212-161806.zip.
