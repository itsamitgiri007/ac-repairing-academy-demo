# AC Repairing Academy Firebase checklist

## 1. Check the current project without making changes

1. Open [Firebase Console](https://console.firebase.google.com/project/ac-repairing-academy/overview). Under Project settings confirm the project ID is `ac-repairing-academy` and Android package is `com.example.ac_repairing_academy`. Keep the existing project and app registration.
2. Open Build → Functions. Find the HTTP function named exactly `academy`. Record its region, status and trigger URL. The app expects `https://us-central1-ac-repairing-academy.cloudfunctions.net/academy` unless the APK was built with an override. On December 12 this URL returned HTML 404 for an empty POST. If the function is absent here, check the project and region in Google Cloud Run as well. If present, check its latest revision, URL, ingress settings and logs before redeploying. Never paste an ID token into a website.
3. Open Authentication → Users. Confirm the existing administrator is enabled and copy its UID. Open Firestore Database → Data → (default) → users → that UID. The document ID must match the UID exactly. Check that role is the string `admin` and active is the Boolean true if present. Only a trusted project owner should correct a verified administrator profile. Never grant role editing in the app. Missing profiles receive student privileges only. Do not recreate working accounts.
4. Open Firestore Database → Rules. Save a copy of the published rules and compare them with `firestore.rules`. In particular, verify admin reads under `courses/{courseId}/lessons/{lessonId}` and notes. Course reads alone do not authorize subcollection reads. Check App Check enforcement and the device network if rules agree. Keep all current protections. Do not enable test mode.
5. Under Data → courses, open each existing document. Keep its ID. Check Boolean published and active flags. Both must be true for student visibility. Review the content before changing either. Archived courses should have deleted true, active false and published false. The numeric lessons field is catalogue text. The dashboard counts actual documents under each course's lessons subcollection. No placeholder documents are needed. A single failed count makes the total unavailable.
6. Check Build → App Check. This Flutter client sends Firebase Auth tokens but no App Check token. If enforcement is required, arrange Android provider registration and Flutter integration including the API header before rollout. Preserve enforcement. The function's REQUIRE_APP_CHECK=true setting would currently reject requests with 401.

## 2. Prepare private videos and PDFs

1. In Storage → Files, identify the private bucket. Copy its exact name without gs:// or a trailing slash. Confirm no public access, public download links or permanent download tokens are being used for protected files. The app's Storage rules deny direct client access. Keep that restriction.
2. A trusted operator uploads files privately. For example, use `videos/course-id/intro.mp4` and `notes/course-id/intro.pdf`. Use the actual ID and file name, respecting case. PDFs must be at most 25 MB. The admin forms save metadata only.
3. For the standard Storage flow, create a local text file named `functions/.env.ac-repairing-academy` with one line `PRIVATE_MEDIA_BUCKET=YOUR_BUCKET_NAME`. Replace the placeholder. Preserve existing environment settings. Do not put passwords, private keys or signer tokens here. Existing external video signer users must separately review the HTTPS signer, secret handling and playback host. A missing bucket blocks opening files, not listing the library.
4. Have the project administrator check the function's **runtime service account** in Cloud Run. It needs Firestore reads and writes, Authentication user lookup/list/update and token revocation, plus private object reads and permission to sign URLs. Scope object reads to the media bucket and signBlob to the signing identity. Check the IAM Service Account Credentials API. Use least privilege, avoid project Owner and downloaded keys. The Admin SDK uses IAM independently of mobile Firestore rules.

## 3. Release only after explicit approval

The following commands are for the project operator. None of the deployment commands were run during this audit. Save the published rules, function revision and configuration first. Compare with production for unrelated services. Stop if prompted to delete a resource, change billing or weaken security.

1. Check Usage and billing. Deploying Functions requires Blaze. If the project is on Spark, stop for a separate cost decision. Review budget alerts and private Storage availability. See [Firebase Functions setup](https://firebase.google.com/docs/functions/get-started).
2. Use Node.js 22, Firebase CLI and a supported Java runtime for emulators. In PowerShell open the project folder containing firebase.json. Run each line separately.

    ```powershell
    firebase.cmd login
    firebase.cmd projects:list
    firebase.cmd functions:list --project ac-repairing-academy
    npm.cmd --prefix functions ci
    npm.cmd --prefix functions test
    firebase.cmd emulators:exec --only "auth,firestore" --project demo-academy "node --test functions/firestore.emulator.test.js"
    ```

3. After approval for the specific function, deploy only that function. The HTTPS entry point must be reachable by the app. The handler verifies Firebase ID tokens and roles. Do not bypass organizational ingress or IAM restrictions.

    ```powershell
    firebase.cmd deploy --only functions:academy --project ac-repairing-academy
    ```

4. After separate review and approval for each ruleset, use only the line needed. The Storage file denies every direct read and write, so check other apps sharing the bucket first.

    ```powershell
    firebase.cmd deploy --only firestore:rules --project ac-repairing-academy
    firebase.cmd deploy --only storage --project ac-repairing-academy
    ```

5. Check the function response without signing in.

    ```powershell
    curl.exe -i -H "Content-Type: application/json" --data "{}" https://us-central1-ac-repairing-academy.cloudfunctions.net/academy
    ```

    Expect HTTP 401 with a JSON sign-in message. HTML 404 means the expected handler still isn't reachable. A browser address bar sends GET and may return 405. If the real function uses a different URL, verify ownership and use only its trusted HTTPS address in the build. The app sends the user's token there.

6. Build and install the updated APK on the test phone using the existing signing setup. Keep the installed app and its data. For the default URL use `flutter build apk --debug`. For a verified alternate URL use `flutter build apk --debug --dart-define=ACADEMY_API_URL=YOUR_VERIFIED_HTTPS_URL`. Install with `adb install -r build/app/outputs/flutter-apk/app-debug.apk`. Stop on signing mismatch.

## 4. Verify with two roles

1. Sign in as administrator. Confirm both original courses, then refresh the dashboard. Students should equal active plus inactive. Totals include non-admin Auth accounts even if no profile exists. Check Study Notes for all non-archived courses. For HTTP 500 check the matching function log time and IAM. For Firestore permission-denied compare the UID, active flag and published nested rules. For unavailable check connectivity and retry. Record only the status code and time.
2. In a separate test project, create a draft course, edit it and add a lesson and PDF. Paste the private keys above. A PDF may reference a lesson by document ID. Students need a published linked lesson. Standalone PDFs are available to enrolled students without a separate publish switch.
3. Publish and activate the test course. Check a student sees only published previews before enrolment. Assign the course under Students and enrolments. Check the student can view the video and PDF, save progress, and read a published announcement. Verify screenshots and screen recordings are blocked. Check another student cannot open restricted material or reach admin controls.
4. Test expiry, removal, inactive access and course archiving on test records only. Existing signed URLs can remain usable until expiry. Never delete real content to test. Course deletion archives it. Deleting an individual lesson, note or announcement removes its document. Check linked PDFs before removing lessons.
5. If a release fails, stop rollout, keep the diagnostics and have the operator review the saved revision and previous rules before any approved rollback. Do not restore data over live records.

See [environment configuration](https://firebase.google.com/docs/functions/config-env) and [signed URL permissions](https://cloud.google.com/storage/docs/access-control/signing-urls-with-helpers).
