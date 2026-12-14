# AC Repairing Academy

Android app (Flutter) for RK Home Appliances' AC repairing courses: video lessons, PDF notes,
student enrolments, and admin tools.

- Backend: Go + MongoDB + Cloudflare R2, in a separate repo (`ac-repairing-academy-backend`).
- Web admin portal: `https://<api-domain>/admin/`.
- **Developers and AI tools: start with [CLAUDE.md](CLAUDE.md).**

```bash
flutter pub get
flutter run                                   # talks to https://ac.bairasi.com by default
flutter run --dart-define=API_BASE_URL=https://your-api   # another backend
flutter analyze && flutter test
```

The app no longer uses Firebase. The old setup is kept for reference only:
`docs/legacy-firebase/`, `functions/`, `firebase.json` and `firestore.rules`.
