# AC Repairing Academy

The default Android app uses Firebase Authentication and Cloud Firestore on Spark. Use the existing Flutter project, Android registration and lockfile. Do not pass ACADEMY_API_URL to a Spark build.

- See [Firebase setup](FIREBASE_SETUP.md) before testing a new installation.
- See [development status](DEVELOPMENT_STATUS.md) for test coverage and limits.
- Run `flutter analyze`, `flutter test` and `flutter build apk --debug` from the project directory.
- For local rules tests, install the locked test dependencies with `npm.cmd --prefix functions ci` and run `firebase.cmd emulators:exec --only "auth,firestore" --project demo-academy "node --test functions/firestore.emulator.test.js"`. Node and the emulator tools are for development only.

The previous server implementation, deployment instructions and feature descriptions remain in functions/, LEGACY_FUNCTIONS_SETUP.md and LEGACY_README.md for reference. They are outside the current release. Do not deploy them for Spark.
