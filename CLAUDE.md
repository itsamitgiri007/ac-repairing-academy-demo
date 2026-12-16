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
| `lib/main.dart` | app entry (`AcademyApp`: light/dark/black theme), `LoginScreen`, `MainShell` (☰ drawer + 4 tabs, side rail on wide screens), `HomeScreen` (continue learning, explore carousel, quick links), `CourseGrid`/`CourseCard`, `ProfileScreen` |
| `lib/academy/look.dart` | **palette getters** (`navy`, `blue`, `ink`, `blueGrey`, `paleBlue`, `surface`, `line`, `pageBg`, `ok*/warn*/errBg`), `ThemeController` (system / light / dark / black, saved on the device), `buildTheme`, `pickTheme` sheet, `BrandMark`, `Thumb` (16:9 thumbnail with branded placeholder), `appName` |
| `lib/academy/api.dart` | **the only HTTP client.** `apiBaseUrl`, certificate pinning, session (access + refresh tokens), `Api.instance.call()`, multipart upload to R2 |
| `lib/academy/service.dart` | `AcademyService.request(action)` adapter used by older screens, error helpers, `AcademySession` (login / inactive / main gate, silent update check) |
| `lib/academy/catalogue.dart` | `watchCatalogue()` stream: reloads on `contentVersion` changes and when an enrolment expires |
| `lib/academy/student.dart` | course content (lessons with thumbnails, **PDF notes shown under their lesson**, course-wide notes), Notes tab grouped by chapter, video player (`_LessonPlayer`: speed, seek step, double-tap seek, auto-rotate, notes + all lessons under the video; `PlayerPrefs` saved on the device), PDF viewer (`_PdfScreen`, native renderer) |
| `lib/academy/admin.dart` | in-app admin: dashboard, courses → lessons (video upload) / PDF notes, students (create, activate, reset password, enrolments), links to payments + support inbox |
| `lib/academy/shop.dart` | **Explore** tab: course search, course details (intro video, demo images, description, policy, curriculum, free previews, price plans), UPI pay screen (QR, `upi://pay` deep link, UPI ID copy, WhatsApp), "I have paid" proof upload, payments list (students: own; admins: approve/reject) |
| `lib/academy/support.dart` | Help & support: conversations with attachments (≤ 3 images/PDFs, 5 MB), same screens as the admin inbox |
| `lib/academy/profile.dart` | Google sign-in (`GoogleAuth`, button), onboarding / edit profile form (`ProfileForm`), `Analytics` (Firebase if configured + install ping), `openExternal`/WhatsApp links |
| `lib/academy/update.dart` | "Check for updates": asks the API, downloads the APK, opens the Android installer (or the Play Store) |
| `android/app/src/main/kotlin/com/bairasi/acacademy/MainActivity.kt` | `FLAG_SECURE` (blocks screenshots and screen recording), PDF renderer channel `ac_repairing_academy/pdf`, update channel `ac_repairing_academy/update` |

- After any admin write, bump `Api.instance.contentVersion` so the student screens reload.
- **Navigation:** app bar with **☰ menu** (drawer holds every section: learn tabs, payments, support, profile, appearance, updates, about, sign out — add new sections there, not as new tabs), support + profile icons, and 4 bottom tabs:
  - students: Home · My Courses · **Explore** · Notes
  - admins: Home · Courses · Admin · Notes (Explore is in the drawer)
  - width ≥ 840 dp (tablets / landscape): `NavigationRail` instead of the bottom bar; content is capped at 900 dp (`readable()`).
- **Theme:** colours come from the getters in `look.dart`, never hard-coded `Colors.white` for surfaces. A theme change rebuilds every widget once (`reassembleApplication`), so `const` widgets using palette getters are not allowed (the analyzer enforces it).
- **Branding:** app name "RK Home Appliances Training Institute" (`appName`, `android:label`).
  - Logo (client's badge): `assets/images/logo_badge.webp` (large: login, splash, launcher) and the "RK" monogram
    `assets/images/logo_mark.png` (small sizes: app bar, portal favicon, certificate seal). `BrandMark` picks by size.
    Launcher icon: adaptive (`mipmap-anydpi-v26`, white background + `drawable-nodpi/ic_launcher_foreground.png`).
  - **ISO 9001:2015:** `IsoBadge` (login, home hero, About) opens `assets/images/iso_9001_certificate.jpg`; the completion
    certificate page says "ISO 9001:2015 certified institute".
- **Shop:** lessons without a video are drafts on the server and are shown in the course details as "Coming soon"; `comingSoon` counts come from the catalog API.
- **Onboarding:** a student with `onboarded=false` (new account, Google or email) sees `ProfileForm(onboarding: true)` before the app.
- **Progress:** "Mark as completed" in the player (auto at 95 % watched); ✓ on lessons, progress bars on course cards, course page and Explore tiles (`ProgressLine`).
- **Certificates:** when every lesson is completed the course page shows a 🎓 card (and the player offers it after the last lesson); it opens `https://…/certificate/{code}` in the browser (print → Save as PDF, share the link to prove it).
- **Forgot password:** login → "Forgot password?" → `ForgotPasswordScreen` (email → 6-digit code → new password → signed in). Shown only when the server says `passwordReset` (Resend configured); otherwise the old "contact the academy" message.
- **Video watermark (anti-piracy):** `VideoWatermark` over every video (lessons, previews, intro): the viewer's email,
  phone, date/time and a short user id, faint, jumping to a random place every 4–10 s and sometimes blinking out.
  A camera recording of the screen then shows who leaked it. Nothing is stored.
- **Legal (Play Store):** `LegalConsent` under the sign-in button; Profile → Privacy policy / Terms / Refund policy
  (`openLegal`) and **Delete my account** (`deleteMyAccount`, students only). Pages live on the backend. See [PLAY_STORE.md](PLAY_STORE.md).
- **Coming soon:** `ComingSoonTile` on the UPI pay screen (Razorpay) and in Profile (Play Store), plus a list in About. Remove them when those launch.
- **Profile photo:** tap the avatar in Profile; `compressAvatar` makes a 256 px JPEG (~20 KB, `package:image`, off the UI thread) before upload.
- **Sharing the app:** send `https://ac.bairasi.com/download` (always the newest published APK). Everyone who installed it gets later releases through the in-app update prompt, as long as every APK is signed with the same release key and has a higher `+N`.
- **Player:** speeds 0.5–3× plus a custom slider; skip step 5/10/15/30 s (settings sheet) and double-tap left/right; auto-rotate (turn sideways → full screen) can be switched off; all saved on the device.
  - Seeking/start delay depended on the file: the server now re-packs uploads with ffmpeg faststart (see the backend CLAUDE.md).
- Admins can upload from the app **or** the web portal. Both use the same API.

## Security decisions (keep them)

- **Certificate pinning.** The Dart client trusts **only** the roots in `assets/certs/api_roots.pem` for the API host:
  Let's Encrypt (ISRG X1/X2, YR/YE) **plus the CAs Cloudflare uses for proxied domains** (Google Trust Services R1–R4,
  SSL.com) since 1.7.0, so the API can move behind Cloudflare (orange cloud) without breaking installed apps.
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
| Version | `pubspec.yaml` `version: 1.8.0+10`; the `+N` is the versionCode used by the update check |
| Google sign-in | no app config: the Web client id comes from the server (`GOOGLE_CLIENT_IDS`). Console steps: [GOOGLE_SETUP.md](GOOGLE_SETUP.md) |
| Firebase Analytics | on: `android/app/google-services.json` (project `ac-appliance-academy-4c187`) is committed; the Gradle plugin is applied only when the file exists |

### Changing the domain (`ac.bairasi.com` is temporary)

1. Update the default `apiBaseUrl` in `lib/academy/api.dart`, or build with `--dart-define`.
2. If the new host's certificate is **not** issued by Let's Encrypt, add the new CA root PEM to `assets/certs/api_roots.pem`. Ship that app update **before** switching DNS.
3. Backend steps (`PUBLIC_BASE_URL`, R2 CORS) are in the backend's `CLAUDE.md`.

## Building a release APK

The release signing key is **not in git**. It lives in a separate folder, `ac-academy-signing/` (outside the repo), on the original developer's machine:
- `ac-academy-release.jks`, alias `acacademy`
- `signing.env`, which holds the passwords

**Back it up somewhere safe and hand it over privately.** Losing it means existing installs can never be updated.

> **Handover note (2026-12):** the signing folder was transferred directly to the production team.
> It must only ever move by private, direct transfer (USB stick or in person). **Never by email, chat or GitHub.**
> Anyone holding it can publish updates that installed phones will accept.
> See [HANDOVER.md](HANDOVER.md) for building the identical APK, and [HANDOVER_HI.md](HANDOVER_HI.md) (Hindi) for the client: daily admin tasks, monthly running costs and maintenance.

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
- [x] **Google Sign-In:** built in. Switch it on with the console steps in [GOOGLE_SETUP.md](GOOGLE_SETUP.md). Release-key SHA-1: `97:81:CA:91:84:C0:7A:24:93:A7:3D:25:09:D3:AF:55:8F:B9:10:21`.
- [ ] **Razorpay:** replace the manual UPI proof step (backend plan in its CLAUDE.md). Keep the UPI flow as a fallback.
- [ ] 2FA for admins.
- [x] **Forgot password by email** (6-digit code, Resend).
- [ ] **In progress:** Razorpay and Play Store (shown in the app as "coming soon").
- [x] Lesson progress and certificates.
- [ ] Offline downloads (would need DRM-style encryption).

## Tests

`flutter analyze` and `flutter test` (`test/widget_test.dart`) cover:
- the pinned certificate bundle
- media-URL validation
- role parsing
- course parsing
- the login and registration screen
- rupee formatting, plan lengths, onboarding fields and upload content types

The backend has its own end-to-end test.
