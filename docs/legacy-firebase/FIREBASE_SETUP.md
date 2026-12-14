# Firebase Spark setup

The Android MVP uses the existing project ac-repairing-academy, Firebase Authentication and Cloud Firestore. The app has no Cloud Functions endpoint configuration. The archived Functions source and documentation are for future work.

## Review before changing Firebase

1. Confirm the Firebase project and Spark plan in the Console. Verify that Email/Password sign-in is enabled. Keep existing Auth accounts and Firestore document IDs.
2. Verify that the administrator's Auth UID matches users/UID in Firestore. Its role must be the string admin. The activity flag can be absent for legacy records and must be Boolean true when present. The project owner manages administrator roles.
3. Save the deployed Firestore rules and compare them with firestore.rules. Retain other production protections. Obtain owner approval before publishing the reviewed Firestore rules. Existing rules may reject reactivation of enrolments or merges that preserve legacy fields.
4. Confirm that demo courses have Boolean published and active flags. Students see only assigned courses with both flags true and a current enrolment. An enrolment is stored at users/UID/enrollments/courseId. Its optional expiresAt is a Firestore timestamp or null. An optional active value must be Boolean true to grant access. Legacy enrolments without active remain supported. The app can re-enable an inactive assignment without changing its ID.
5. Sign in as the test student to create a student-only Firestore profile if needed. The roster reflects Firestore profiles. Account-level Auth administration stays in the Firebase Console.

## Demonstration data

- Use an approved test course and student account. Create or edit lessons and notes using the bundled sample option or a direct HTTPS URL you are authorized to share. The course and lesson must be published for student lesson access.
- Select a named lesson when linking a PDF. Choose Course-wide note for a standalone PDF. Legacy notes without lessonId need an approved edit to set it to an empty string or a valid lesson reference. PDFs must be under 25 MB and served without redirects.
- The app protects Firestore records with rules. Public HTTPS URLs and files bundled in the APK are reusable outside the app. Use non-confidential content. Firebase Storage, paid hosting, billing and Functions are outside the MVP setup.
- Run final checks on Android with both roles, including active, inactive, expired and removed access, count changes, empty states, video, PDFs, and capture blocking. Use the emulator for destructive checks.
