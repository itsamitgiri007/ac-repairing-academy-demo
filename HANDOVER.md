# Handover guide for the production team

Read this first, then `CLAUDE.md` (app) and the backend repo's `CLAUDE.md`.

## What exists

| Part | Where |
|---|---|
| Android app (Flutter) | this repo, package `com.bairasi.acacademy` |
| Backend API + web admin portal (Go) | repo `ac-repairing-academy-backend` (separate). Runs on Coolify at `https://ac.bairasi.com` (temporary domain) |
| Database | MongoDB Atlas, database `ac_academy` |
| Files (videos, PDFs, images, APKs) | Cloudflare R2 bucket `rk-home-appliances` (private) |
| Admin portal | `https://ac.bairasi.com/admin/` (works on phones too) |
| Release signing key | folder `ac-academy-signing/` (handed over **privately**; never by email, chat or GitHub) |

## 1. Get the exact same APK that users have

**Option A: download it (no tools needed)**
1. Portal → **App releases**. Every uploaded APK is listed with its version.
2. The app's own update check downloads the latest *published* release from there.

**Option B: build it from source (identical signature)**
1. Install:
   - Flutter (stable)
   - Android SDK (Android Studio)
   - JDK 17
2. Clone this repo and run `flutter pub get`.
3. Put the signing folder **next to** the repo: `..\ac-academy-signing\` (contains `ac-academy-release.jks` and `signing.env`).
4. Build:
   ```powershell
   Get-Content ..\ac-academy-signing\signing.env | % { $k,$v = $_ -split '=',2; if ($k) { Set-Item "env:$k" $v } }
   flutter build apk --release
   ```
5. Output: `build/app/outputs/flutter-apk/app-release.apk`.
6. Verify the signature: `apksigner verify --print-certs app-release.apk` → SHA-1 must be `97:81:CA:91:84:C0:7A:24:93:A7:3D:25:09:D3:AF:55:8F:B9:10:21`.
   - **If it differs, installed phones will refuse the update.**

The same commit + same key gives a functionally identical APK. The bytes can differ slightly between machines; that's normal.

## 2. Ship an app update
1. Bump `version:` in `pubspec.yaml`. The number after `+` must go up (1.2.0+3 → 1.2.1+4).
2. Build as above.
3. Portal → **App releases** → **Upload APK**:
   - Use the same version code.
   - Fill in "What's new".
   - Tick *Publish*. Tick *Mandatory* only for breaking changes.
4. Phones see it on next start, or from Profile → Check for updates.

## 3. Backend: deploy and configure
- Coolify → project "AC Repairing Academy" → `ac-repairing-academy-backend`.
  - Push to `master`, then click **Deploy**.
- Environment variables: see the backend `.env.example` for every key. Secrets live only in Coolify, never in git.
- Health: `https://ac.bairasi.com/healthz`.
- **After the first deploy of this version:** the server re-packs existing videos for fast streaming. Look for the log line `video optimized for streaming`.

## 4. First-time setup in the portal (academy staff)
1. **Settings:**
   - UPI ID and payee name
   - upload the **UPI QR** image
   - WhatsApp number (with country code)
   - support email and hours
   - payment note
2. **Courses** → open each course and set:
   - **price plans** (6 months / 12 months / 2 years / lifetime, or custom)
   - description and policy
   - intro video
   - demo images
   - lesson thumbnails
   - mark 1–2 lessons as **Free preview**
3. **Payments:** students' UPI proofs appear here. Approving grants access for the plan length.
4. **Support:** student questions. You can also message a student from their page.
5. **Students:**
   - block or unblock
   - reset password
   - grant or remove courses manually

## 5. Google Sign-In and Firebase
See [GOOGLE_SETUP.md](GOOGLE_SETUP.md): Google Cloud consent screen (External), OAuth clients (Web + Android), the
`GOOGLE_CLIENT_IDS` variable, and optional Firebase Analytics.

## 6. Before going live (owner's checklist)
- [ ] Move to the final domain (steps in both CLAUDE.md files). Ship the app update **before** switching DNS if the CA changes.
- [ ] Rotate the temporary credentials:
  - R2 token
  - Atlas DB user password
  - `JWT_SECRET`
  - restrict Atlas network access (currently 0.0.0.0/0)
- [ ] Change the demo admin and student passwords.
- [ ] Google consent screen: add a privacy policy, then **Publish app**.
- [ ] Google Play: see the Play Store notes in both CLAUDE.md files (switch `UPDATE_CHANNEL`, remove self-update).
- [ ] Razorpay (later): plan in the backend CLAUDE.md → "Course shop".
