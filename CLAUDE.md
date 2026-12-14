# AC Repairing Academy — Flutter app

Guide for developers and AI coding tools. Read this first.

- **Client:** RK Home Appliances, Meerut.
- **App:** a students-and-admin Android app for AC repair courses.
- **Backend:** a separate Go repo, `vishalboii/ac-repairing-academy-backend`, with its own `CLAUDE.md`:
  - REST API on Coolify
  - MongoDB Atlas
  - private Cloudflare R2 bucket for videos, PDFs and APKs
  - web admin portal at `/admin/`
- **Firebase:** fully removed (2026-12).
  - The old Firebase code and docs are kept in `docs/legacy-firebase/`, `functions/`, `firebase.json` and `firestore.rules`, for reference only.
  - **Do not deploy them.**

## Code map (everything is one library: `lib/main.dart` + `part` files)

| File | What |
|---|---|
| `lib/main.dart` | app entry, theme, `LoginScreen`, `MainShell` (tabs), home/courses UI, `ProfileScreen` (check for updates, change password, logout) |
| `lib/academy/api.dart` | **the only HTTP client.** `apiBaseUrl`, certificate pinning, session (access + refresh tokens), `Api.instance.call()`, multipart upload to R2 |
| `lib/academy/service.dart` | `AcademyService.request(action)` adapter used by older screens, error helpers, `AcademySession` (login / inactive / main gate, silent update check) |
| `lib/academy/catalogue.dart` | `watchCatalogue()` stream: reloads on `contentVersion` changes and when an enrolment expires |
| `lib/academy/student.dart` | course content, video player (`_LessonPlayer`), PDF viewer (`_PdfScreen`, native renderer) |
| `lib/academy/admin.dart` | in-app admin: dashboard, courses → lessons (video upload) / PDF notes, students (create, activate, reset password, enrolments) |
| `lib/academy/update.dart` | "Check for updates": asks the API, downloads the APK, opens the Android installer (or the Play Store) |
| `android/app/src/main/kotlin/com/bairasi/acacademy/MainActivity.kt` | `FLAG_SECURE` (blocks screenshots and screen recording), PDF renderer channel `ac_repairing_academy/pdf`, update channel `ac_repairing_academy/update` |

- After any admin write, bump `Api.instance.contentVersion` so the student screens reload.
- Admins can upload from the app **or** the web portal. Both use the same API.

## Security decisions (keep them)

- **Certificate pinning.** The Dart client trusts **only** the roots in `assets/certs/api_roots.pem` (Let's Encrypt ISRG Root X1 and X2) for the API host.
  - User-installed CAs (Burp, Charles, mitmproxy) are rejected.
  - `--dart-define=API_PINNING=false` exists only for testing against a host with a different CA, or a local dev server. Never ship a build with it.
- **Native traffic.** `res/xml/network_security_config.xml` allows HTTPS only, with system CAs only (no user CAs, even in debug builds). This covers native traffic such as the video player and R2 downloads.
- **Media links.** Video and PDF URLs are short-lived presigned R2 links, fetched per play. The bucket has no public URL.
- **Screen capture.** `FLAG_SECURE` is set on the activity.
- **Token storage.** The refresh token lives in `flutter_secure_storage` (Android Keystore). The access token is kept in memory only.

## Configuration

| What | Where |
|---|---|
| API URL | `--dart-define=API_BASE_URL=...`, default `https://ac.bairasi.com` in `api.dart` |
| Package id | `com.bairasi.acacademy` (`android/app/build.gradle.kts`). **Never change after release.** |
| Version | `pubspec.yaml` `version: 1.1.0+2`; the `+N` is the versionCode used by the update check |

### Changing the domain (`ac.bairasi.com` is temporary)

1. Update the default `apiBaseUrl` in `lib/academy/api.dart`, or build with `--dart-define`.
2. If the new host's certificate is **not** issued by Let's Encrypt, add the new CA root PEM to `assets/certs/api_roots.pem`. Ship that app update **before** switching DNS.
3. Backend steps (`PUBLIC_BASE_URL`, R2 CORS) are in the backend's `CLAUDE.md`.

## Building a release APK

The release signing key is **not in git**. It lives in a separate folder, `ac-academy-signing/` (outside the repo), on the original developer's machine:
- `ac-academy-release.jks`, alias `acacademy`
- `signing.env`, which holds the passwords

**Back it up somewhere safe and hand it over privately.** Losing it means existing installs can never be updated.

```powershell
# load ACADEMY_KEYSTORE_FILE / ACADEMY_KEYSTORE_PASSWORD / ACADEMY_KEY_ALIAS / ACADEMY_KEY_PASSWORD
Get-Content ..\ac-academy-signing\signing.env | % { $k,$v = $_ -split '=',2; Set-Item "env:$k" $v }
flutter build apk --release
# -> build/app/outputs/flutter-apk/app-release.apk
```

To ship an update:
1. Bump `version` in `pubspec.yaml`. The `+N` must increase.
2. Build the release APK.
3. Upload it in the web portal → **App releases**, with the same versionCode. Tick *mandatory* to force the update.

## Roadmap / TODO

- [ ] **Play Store:** after approval, set `UPDATE_CHANNEL=playstore` and `PLAY_STORE_URL` on the backend. In the app, remove the `REQUEST_INSTALL_PACKAGES` permission and the update `FileProvider` from `AndroidManifest.xml`, because Play forbids self-updating apps. The update check then opens the store.
- [ ] **Google Sign-In + 2FA:** the "Continue with Google" button was removed on purpose. It needs the client's Google Cloud OAuth client and the SHA-1 of the release key (`97:81:CA:91:84:C0:7A:24:93:A7:3D:25:09:D3:AF:55:8F:B9:10:21`).
- [ ] **Forgot password by email:** the dialog currently tells students to contact the academy (an admin resets the password in the portal or the app). Needs the backend mail API (see the backend TODO).
- [ ] Lesson progress, certificates, offline downloads (would need DRM-style encryption).

## Tests

`flutter analyze` and `flutter test` (`test/widget_test.dart`) cover:
- the pinned certificate bundle
- media-URL validation
- role parsing
- course parsing
- the login and registration screen

The backend has its own end-to-end test.
