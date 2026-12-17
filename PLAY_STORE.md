# Publishing on Google Play: checklist

Everything Google Play asks for, and where it is in this project.

## Required links (all served by the backend, public)

| Play Console field | URL (replace the domain after the move) |
|---|---|
| Privacy policy | `https://ac.bairasi.com/privacy` |
| Account deletion URL (Data safety → Data deletion) | `https://ac.bairasi.com/delete-account` |
| Terms of use (store listing / description) | `https://ac.bairasi.com/terms` |
| Refund & cancellation policy | `https://ac.bairasi.com/refund-policy` |
| All of the above | `https://ac.bairasi.com/legal` |

- The business address and grievance officer shown on these pages are edited in **portal → Settings → Legal pages**.
  The support email and WhatsApp there are shown too. **Fill in the grievance officer's name before publishing.**
- In the app: the sign-in screen says "By continuing you agree to our Terms of Use and Privacy Policy" (links), and
  Profile has Privacy policy, Terms of use, Refund policy and **Delete my account** (in-app deletion is mandatory on Play).
- The texts are a sensible starting point, not legal advice: have the client (or their CA / lawyer) read them,
  especially the refund rules.

## Data safety form (answers that match the code)

**Does the app collect or share user data?** Yes, collected. Not sold. Not shared with third parties for their own use
(Google, MongoDB, Cloudflare, Resend and the host only process it for us: "service providers" don't count as sharing).

**Is all data encrypted in transit?** Yes (HTTPS only, certificate pinning).

**Can users request deletion?** Yes: in the app (Profile → Delete my account) and at `/delete-account`.

| Data type | Collected | Required? | Purpose |
|---|---|---|---|
| Personal info → Name | Yes | Required | Account management, app functionality |
| Personal info → Email address | Yes | Required | Account management, app functionality, communications (password codes) |
| Personal info → Phone number | Yes | Optional | App functionality (sign-in with mobile number, offline admission form), communications (support / payment follow-up) |
| Personal info → Address (city, state only) | Yes | Optional | App functionality (profile, offline admission form) |
| Personal info → User IDs | Yes | Required | Account management |
| Financial info → Purchase history | Yes | Required for buying | App functionality (course access) |
| Financial info → Other (UPI transaction reference) | Yes | Required for buying | Fraud prevention, app functionality (course payments, offline admission booking) |
| Photos | Yes | Optional | App functionality (profile photo, payment screenshot, support attachments) |
| Files and docs | Yes | Optional | App functionality (PDF support attachments) |
| Messages → Other in-app messages | Yes | Optional | Customer support |
| App activity → App interactions | Yes | Required | Analytics, app functionality (progress, lessons watched) |
| App info and performance → Diagnostics | Yes | Required | Analytics |
| Device or other IDs | Yes (random install ID, Firebase app instance ID) | Required | Analytics, fraud prevention |

Not collected: location (precise), contacts, SMS, call logs, calendar, audio, health, web history, advertising ID
(disabled in `AndroidManifest.xml`: `google_analytics_adid_collection_enabled=false`).

## Other Play Console answers

- **Ads:** No ads.
- **App access:** give the reviewers a test student account (email + password) that is enrolled in one course,
  and say "Sign in with the details below; course content is visible after sign-in."
- **Target audience:** 18+ (the terms allow under-18s only with a parent/guardian). Not designed for children.
- **Content rating questionnaire:** Education app; no violence/sexual content/gambling; users can communicate only
  with the institute (support chat), not with each other.
- **Financial features:** none (payments are made in the user's own UPI app; Razorpay later → declare then).
- **Government / health / news:** no.

## Build changes for the Play version (do these when uploading)

1. **Remove self-update.** Play forbids apps that install APKs themselves:
   - delete `REQUEST_INSTALL_PACKAGES` and the update `FileProvider` from `android/app/src/main/AndroidManifest.xml`;
   - on the server set `UPDATE_CHANNEL=playstore` and `PLAY_STORE_URL=https://play.google.com/store/apps/details?id=com.bairasi.acacademy`.
2. **Upload an App Bundle**, not an APK: `flutter build appbundle --release` (same signing env as the APK).
   Enrol in **Play App Signing**; keep the current keystore as the *upload key*. Then add the **Play app-signing
   SHA-1** (Play Console → App integrity) to the Android OAuth client in Google Cloud, otherwise Google sign-in fails
   for Play installs.
3. Store listing assets: app icon 512×512 (`assets/images/logo_badge.webp` → export PNG), feature graphic 1024×500,
   at least 2 phone screenshots (screenshots are blocked in the app by `FLAG_SECURE`: take them from a debug build
   with the flag removed, or from the emulator).
4. Remove the "Coming soon: Google Play Store" tile in Profile and the About list (`ComingSoonTile`).
