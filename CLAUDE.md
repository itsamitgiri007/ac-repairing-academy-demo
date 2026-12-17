# AC Repairing Academy — Flutter app

Guide for developers and AI coding tools. Read this first.

- **Client:** RK Home Appliances, Meerut.
- **App:** a students-and-admin Android app for AC repair courses.
- **Backend:** a separate Go repo, `itsamitgiri007/ac-repairing-academy-backend`, with its own `CLAUDE.md`:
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
| `lib/academy/offline.dart` | **Offline training**: home `OfflineBanner` ("Want to Join Offline Classes?", hidden when switched off in the portal), `OfflineTrainingScreen` (intro, centre video tour, photos, programme, courses + batches, fees, stay & food, terms, my admissions), `AdmissionFormScreen`, `AdmissionScreen` (UPI pay + proof, status, receipt `RKA-…`, cancel) |
| `lib/academy/support.dart` | Help & support: conversations with attachments (≤ 3 images/PDFs, 5 MB), same screens as the admin inbox |
| `lib/academy/profile.dart` | Google sign-in (`GoogleAuth`, button), onboarding / edit profile form (`ProfileForm`), `Analytics` (Firebase if configured + install ping), `openExternal`/WhatsApp links |
| `lib/academy/look.dart` → `AgencyCredit` | "Designed & developed by Six Sigma Digital" (login, Profile, About), opens the agency contact page |
| `lib/academy/update.dart` | "Check for updates": asks the API, downloads the APK, opens the Android installer (or the Play Store) |
| `android/app/src/main/kotlin/com/bairasi/acacademy/MainActivity.kt` | `FLAG_SECURE` (blocks screenshots and screen recording), PDF renderer channel `ac_repairing_academy/pdf`, update channel `ac_repairing_academy/update` |

- After any admin write, bump `Api.instance.contentVersion` so the student screens reload.
- **Navigation:** app bar with **☰ menu** (drawer holds every section: learn tabs, payments, support, profile, appearance, updates, about, sign out — add new sections there, not as new tabs), support + profile icons, and 4 bottom tabs:
  - students: Home · My Courses · **Explore** · Profile (since 1.9.0; Study notes and Offline training are in the drawer, notes also stay inside each course)
  - admins: Home · Courses · Admin · Profile (Explore is in the drawer)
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
- **Sharing the app:** send `https://api.rkhomeappliancestraininginstitute.com/download` (always the newest published APK). Everyone who installed it gets later releases through the in-app update prompt, as long as every APK is signed with the same release key and has a higher `+N`.
- **Player:** speeds 0.5–3× plus a custom slider; skip step 5/10/15/30 s (settings sheet) and double-tap left/right; auto-rotate (turn sideways → full screen) can be switched off; all saved on the device.
  - Seeking/start delay depended on the file: the server now re-packs uploads with ffmpeg faststart (see the backend CLAUDE.md).
- Admins can upload from the app **or** the web portal. Both use the same API.

## 1.9.0 (11): client change list, 2026-12-17
- **Sign in with email or mobile number** + password (same field, sent as `email`; the server accepts both). Registration has an optional mobile.
- **Chapters:** `groupByChapter()` (student.dart) orders lessons as course-level lessons first, then each chapter (`ChapterHeader`:
  title, count, description). Used on the course page and in Explore → course details; the player follows the same order.
  In-app admin lesson form has a Chapter choice (chapters themselves are created in the web portal).
- **GST on top + coupons:** Explore tiles / plans show "+ 6% GST" (`gstNote`); the pay screen has a coupon box + offer chips
  (`GET coupons`), a live quote (`POST payments/quote`) with price / discount / GST / total, and sends `coupon` with the payment.
  The UPI amount is the quoted total. Payment cards show the breakdown.
- **Home:** "Online courses" (was Explore / All courses); offline banner under the hero.
- Plans: 1 year only (6-month plans removed on the server).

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
| API URL | `--dart-define=API_BASE_URL=...`, default `https://api.rkhomeappliancestraininginstitute.com` in `api.dart` (since 1.9.0; apps ≤ 1.8.0 still use `ac.bairasi.com`, keep that domain on the backend until nobody uses them) |
| Package id | `com.bairasi.acacademy` (`android/app/build.gradle.kts`). **Never change after release.** |
| Version | `pubspec.yaml` `version: 1.9.1+12`; the `+N` is the versionCode used by the update check |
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

## Work log: 2026-12-16 session

Shipped (app 1.3.0 → **1.8.0 (10), published**; backend deployed):

| Version | What |
|---|---|
| 1.3.0 | Rebrand "RK Home Appliances Training Institute", ☰ drawer + responsive rail, light/dark/black themes, thumbnails everywhere, "coming soon" chapters, notes under each lesson, player skip step / double-tap / auto-rotate, Hindi handover with running costs |
| 1.4.x | Lesson progress (mark completed, auto at 95 %, progress bars), profile photo (compressed to 256 px JPEG), Firebase Analytics (`google-services.json`), share link `/download` |
| 1.5.0 | Course completion certificates (public verifiable page `/certificate/{code}`, withdraw from portal) |
| 1.6.0 | Forgot password by email (6-digit code via Resend); Razorpay + Play Store shown as "coming soon" |
| 1.7.0 | Client logo (badge + "RK" monogram) as app icon, splash, brand mark, portal favicon; ISO 9001:2015 badge + certificate viewer; pinned roots now include Cloudflare's CAs; faster course lists (bulk/parallel queries on the server) |
| 1.8.0 | Moving anti-piracy watermark on videos; legal pages + consent line + in-app account deletion; no advertising ID; `PLAY_STORE.md` |

Data / settings done on production: 7 client courses with 29 chapters (drafts until a video is added), dummy plans
6 months ₹1,000 / 12 months ₹1,500 on every course, grievance officer and address in portal → Settings → Legal pages.

Done by the owner: Coolify deploys, Firebase Android app, Resend key in Coolify, legal settings, 1.8.0 published.

Still open from this session:
- [ ] ISO certificate image shows **Certificate No: XXXXXXXXXXX** and the name "RK HOME APPLIANCE **AND** TRAINING INSTITUTE":
      get the final scan from the client and replace `assets/images/iso_9001_certificate.jpg`; confirm the official name.
- [ ] Verify a domain in Resend and set `MAIL_FROM` (until then reset codes only reach the Resend account owner).
- [ ] Rotate before go-live: Google Web client secret and Resend key (both were pasted in chat), R2 token, Atlas password, `JWT_SECRET`.
- [ ] Google OAuth consent screen: External + test users, or publish it.
- [ ] Real prices; UPI ID / QR / WhatsApp in portal → Settings; upload the chapter videos.
- [ ] Have the client (or their CA / lawyer) read `/privacy`, `/terms`, `/refund-policy`.

### Next: server move to India + new domain + Cloudflare (planned for Sunday)
- [ ] **New domain:** send it to the developer *before* the move. Build an app version with the new `API_BASE_URL`
      (default in `lib/academy/api.dart`) and publish it **first**. During the move, put **both** domains on the app in
      Coolify, so phones still on `ac.bairasi.com` keep working until everyone has updated. Then `PUBLIC_BASE_URL`,
      R2 CORS origin, Google OAuth "Authorised JavaScript origins", Resend sender domain, Play Console URLs.
- [ ] **New VPS in India:** Coolify, same GitHub repo, same env vars (`backend/.env.production`); in Atlas →
      Network Access allow the new server IP. Keep the old server for a day, then shut it down.
      (The database is already in Mumbai, so this removes the ~140 ms per query.)
- [ ] **Cloudflare orange cloud** (apps ≥ 1.7.0 trust Cloudflare's CAs): SSL/TLS mode **Full (strict)**; VPS firewall
      allows 80/443 **only from Cloudflare's IP ranges**; SSH only from your own IP.
- [ ] **R2 on the company Cloudflare account:** create the bucket; put a key scoped to that bucket (read + write) in
      `backend/.env.production` (never in chat); the developer copies every object with the same keys; then swap the four
      `R2_*` values in Coolify and add the CORS rule for the new domain.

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

## Production state after the move (2026-12-17) — read before touching infra
- **API + portal:** `https://api.rkhomeappliancestraininginstitute.com` (Cloudflare DNS, Coolify at coolify.repeatermock.com).
  `ac.bairasi.com` is being retired by the production team: app ≤ 1.8.0 only knows that domain, so testers install 1.9.0 by hand.
- **Website:** `https://rkhomeappliancestraininginstitute.com` (repo `ac-repairing-academy-frontend`, `API_URL` = the API above).
- **R2:** company Cloudflare account `a9ffeb8a…`, bucket `rk-home-appliances` in the **EU jurisdiction** → `R2_JURISDICTION=eu`
  (endpoint `<account>.eu.r2.cloudflarestorage.com`). All 74 objects were copied with `cmd/r2copy` and verified; the old bucket
  (account `680055…`) has been deleted. Only the company team can log in to that Cloudflare account.
- **R2 CORS gotcha (cost hours):** an AllowedOrigin with a trailing slash (`https://api…com/`) never matches — browsers send the
  origin without it — and the portal only says "Network error while uploading". Test from a terminal:
  `curl -X OPTIONS "<bucket-url>/x" -H "Origin: https://api.rkhomeappliancestraininginstitute.com" -H "Access-Control-Request-Method: PUT"`
  → 204 = OK, 403 = origin not allowed.
- **Resend:** domain `rkhomeappliancestraininginstitute.com` verified; `MAIL_FROM=RK Home Appliances <no-reply@rkhomeappliancestraininginstitute.com>`.
- **Google sign-in:** both origins (`ac.bairasi.com`, `api.rkhomeappliancestraininginstitute.com`) are in the Web client's JS origins.
- **Local DNS:** the developer's Jio router (192.168.29.1) failed to resolve the new domain at first; use Chrome secure DNS / 1.1.1.1.
- **New VPS** (Contabo Cloud VPS 6, 207.180.203.204, region **EU** — not India as planned, so DB queries to Mumbai stay ~140 ms):
  no SSH key yet, root password only. Plan: one SSH key per device (PC, laptop, SSD) in `authorized_keys`, a separate sudo user
  for the second person (not a shared UID-0 account), then disable password + root SSH login and firewall 80/443 to Cloudflare IPs.
- **Still open:** rotate every secret that was pasted in chat (R2 token, Resend key, Atlas password, `JWT_SECRET`, VPS root
  password); Cloudflare SSL **Full (strict)**; offline-training content, GST ticks and coupons in the portal; Razorpay; Play Store.

## Developer credit (agency branding)
Built by **Six Sigma Digital**, Meerut — https://sixsigmadigital.in/ · contact https://sixsigmadigital.in/contact/ ·
+91 7900723050 · info.sixsigmadigital@gmail.com. Keep the small credit line: app `AgencyCredit` (login, Profile, About),
portal footer (`web/admin/index.html`), website footer (`.credit`). Change the details in one place per repo if they change.

## Repositories (since 2026-12-17)
The production team's repos are the **only** main repos; Coolify (coolify.sixsigmadigital.in, project "production")
builds from them through the itsamitgiri007 GitHub app:
- backend `itsamitgiri007/ac-repairing-academy-backend` (`master`) → api.rkhomeappliancestraininginstitute.com
- website `itsamitgiri007/ac-repairing-academy-frontend` (`main`) → rkhomeappliancestraininginstitute.com
- app `itsamitgiri007/ac-repairing-academy-demo` (`master`, built locally, APK uploaded in the portal)
`vishalboii/ac-repairing-academy-backend` / `-frontend` are an **archive** (local remote name `archive`); never push new work there,
and never fork again — forks do not update by themselves, so production silently stays on old code.
