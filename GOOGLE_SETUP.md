# Google Sign-In setup (Android app + web admin portal)

One Google Cloud project serves both. No app rebuild is needed: the app and the portal read the
Web client ID from the server (`GET /api/v1/auth/config`). Until `GOOGLE_CLIENT_IDS` is set on the server,
the "Continue with Google" buttons stay hidden and email sign-in works as before.

Project used so far: **ac-appliance-academy** (Google Cloud console → top bar project picker).

## 1. Branding / consent screen (Google Auth Platform)

Console → **Google Auth Platform** → **Branding** (first visit: *Get started*).

| Step | Value |
|---|---|
| App name | AC Repairing Academy |
| User support email | the academy's Gmail |
| **Audience** | **External**: students sign in with their own Gmail accounts. (*Internal* only works for a Google Workspace organisation's own staff.) |
| Contact email | the developer / academy email |

Then:
- **Branding → Authorized domains:** add `bairasi.com` (and later the final domain).
- **Branding:** app logo, home page `https://ac.bairasi.com`, and privacy policy URL. A privacy policy is required before publishing.
- **Audience:** while the status is *Testing*, only the Gmail addresses listed under **Test users** (up to 100) can sign in.
  - When ready, click **Publish app**.
  - The app only asks for the basic `openid email profile` scopes, so **no Google verification review** is needed.
- **Data access (scopes):** nothing to add. The defaults (`openid`, `email`, `profile`) are enough.

## 2. OAuth clients (Google Auth Platform → Clients → Create client)

### a) Web application: used by the portal AND as the app's "server client ID"
- Name: `AC Academy web`
- Authorized JavaScript origins:
  - `https://ac.bairasi.com`
  - `http://localhost:8080` (local development only)
- Authorized redirect URIs: none needed.
- Copy the **Client ID** (`…apps.googleusercontent.com`). No client secret is used.

### b) Android: lets the Android app ask Google for an ID token
- Name: `AC Academy Android`
- Package name: `com.bairasi.acacademy`
- SHA-1 certificate fingerprint of the **release key** (`ac-academy-release.jks`):
  `97:81:CA:91:84:C0:7A:24:93:A7:3D:25:09:D3:AF:55:8F:B9:10:21`
  - To check: `keytool -list -v -keystore ac-academy-release.jks -alias acacademy`.
  - For debug builds, create a second Android client with the debug key's SHA-1 (`./gradlew signingReport` in `android/`).
  - **On Google Play:** Play re-signs the app with the *app signing key*. Add another Android client with the SHA-1 from Play Console → Setup → App signing.

The Android client ID is never typed into the app. Google matches it by package name + SHA-1.

## 3. Turn it on in the server (Coolify)

Coolify → ac-repairing-academy-backend → Environment Variables:

```
GOOGLE_CLIENT_IDS=<WEB client id>,<ANDROID client id>
```

- The Web ID must come **first**.
- Save, then click **Redeploy**.
- Check: `https://ac.bairasi.com/api/v1/auth/config` should show `"google":true`.

## 4. How accounts are matched
- A Google sign-in with an email that already has an account **links** to that account. Existing students keep their courses.
- A new email creates a **student** account, and only if registration is enabled (`ALLOW_REGISTRATION=true`). The app then asks for phone, city, state and experience (onboarding).
- Admins can use "Continue with Google" on the portal with the same Gmail as their admin account.
- Google-only users can set a password later in Profile → *Set a password*.

## Troubleshooting
| Symptom | Fix |
|---|---|
| App: "Google sign-in failed" / `DEVELOPER_ERROR` | The Android client's package name or SHA-1 doesn't match the installed APK's signing key. |
| App: Google sign-in works on the phone but the server says invalid token | The Web client ID is missing or not first in `GOOGLE_CLIENT_IDS`. |
| Portal: button missing | `GOOGLE_CLIENT_IDS` is empty, or the deploy hasn't finished. |
| Portal: "origin not allowed" | Add the exact portal origin to the Web client's JavaScript origins (it can take ~5 min to apply). |
| "Access blocked: app not verified / not a test user" | Add the Gmail address as a test user, or publish the app (step 1). |

# Firebase Analytics (optional)

The app already contains Firebase Analytics, but it stays **off** until a config file is added. The academy's own
stats (installs, active students, sign-ups, views, revenue) are on the portal dashboard and need nothing extra.

1. https://console.firebase.google.com → **Add project** → pick the existing Google Cloud project `ac-appliance-academy`.
2. Enable Google Analytics.
3. Add an **Android app**:
   - package `com.bairasi.acacademy`
   - SHA-1 as above
4. Download `google-services.json` and place it at `android/app/google-services.json`.
5. Rebuild the APK. The Gradle plugin is applied automatically when that file exists.
6. Events logged: `login` (password/google), `onboarding_complete`, `begin_checkout`, `payment_proof_sent`, `support_ticket`, `video_play`.
