# CampusPool

Identity-verified university carpooling for Islamabad / Rawalpindi — Android-first,
**$0 to operate** (Firebase Spark + Supabase Free + OpenStreetMap, no credit card).

## What's inside

| Path | What |
|---|---|
| `lib/core/` | config (`--dart-define`), Islamabad institutes + sector presets, theme, spring physics, Liquid Glass + gesture widgets |
| `lib/models/`, `lib/services/`, `lib/providers/` | data model, Firebase/Supabase services, Riverpod providers |
| `lib/features/` | auth & onboarding, discovery map, offer ride, ride details, driver console, live ride + SOS, ratings, reports, verification layers, profile |
| `firestore.rules` / `firestore.indexes.json` | gating, seat ledger, server-side PIN check |
| `database.rules.json` | live-location rules (`liveRides/{driverUid}/{rideId}`) |
| `supabase/storage_policies.sql` | private `verification-docs` bucket + RLS trusting Firebase ID tokens |
| `admin_web/` | static admin review panel (Firebase Hosting) |
| `rules_test/` | emulator tests for the security rules (`npm test`) |

### Security model (no Cloud Functions needed)
* **Verification layers**: Institute ✓ (auto-approved by rules when the verified email matches `institutes/{id}.emailRegex`, else manual), ID ✓, Selfie ✓, License ✓, Vehicle ✓. Users can only move a layer to `pending`; only admins approve.
* **Gating**: booking needs Institute + ID + Selfie; posting also needs License + Vehicle — enforced in UI *and* `firestore.rules`.
* **No overbooking**: every `seatsAvailable` change carries `seatTxRider`, and the rules verify (via `getAfter`) that booking's transition in the same atomic write.
* **Boarding PIN**: stored in a rider-only doc. The driver records a guess (counted), then the rules allow `boarded` only if the guess matches — max 5 guesses.
* **Privacy**: email, registration number, licence last-4 and trusted contacts live in `users/{uid}/private/*` (owner + admins). CNICs are never stored. Plates are shown to riders only after confirmation.
* **Notifications**: Spark has no server code, so app-to-app events go through a Firestore inbox (`users/{uid}/inbox`) that the app turns into local notifications. FCM is wired (FID registration, foreground display, tap routing) for Firebase Console campaigns or an optional relay later.

### Known MVP limits
* Live location is shared while the live-ride screen is open (foreground only — no background service).
* Background push for booking events needs either the app running or a future relay (e.g. a free Cloudflare Worker holding a service account).
* ETA is straight-line × detour factor, not road routing.

## Setup, connection & release checklist

### 0. Tools (once)
```powershell
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase login
```

### 1. Firebase (Spark plan, no card)
1. https://console.firebase.google.com → **Create project** (Analytics on, default account).
2. **Build → Authentication → Get started → Email/Password → Enable**.
3. **Build → Firestore Database → Create database** (Standard edition, region `asia-south1` or nearest, production mode).
4. **Build → Realtime Database → Create database** (locked mode).
5. Cloud Messaging and Crashlytics need no setup on Spark.
6. Connect the app (run in the project folder):
```powershell
flutterfire configure --project=YOUR_PROJECT_ID --platforms=android,web --android-package-name=pk.campuspool.app
```
7. Deploy rules + indexes:
```powershell
firebase use YOUR_PROJECT_ID
```
```powershell
firebase deploy --only firestore,database
```
8. Make yourself admin: Firestore → start collection `admins` → document id = your Firebase Auth UID (Authentication → Users), any field (e.g. `role: "admin"`).

### 2. Supabase (Free plan, no card)
1. https://supabase.com/dashboard → **New project**.
2. **Authentication → Sign In / Providers → Third-Party Auth → Add provider → Firebase** → enter your Firebase project ID.
3. **SQL Editor** → paste `supabase/storage_policies.sql`, replace `__FIREBASE_PROJECT_ID__`, run. (Creates the private `verification-docs` bucket + policies.) Then run the `insert into public.campuspool_admins …` line with your Firebase UID.
4. **Project Settings → API**: copy **Project URL** and **anon/publishable key** into `.env` (copy from `.env.example`) and into `admin_web/config.js`.

### 3. Admin panel (Firebase Hosting, free)
1. Firebase console → Project settings → **Your apps → Web app** config → paste into `admin_web/config.js`.
2. Add your hosting domain to Authentication → Settings → Authorized domains (done automatically for `*.web.app`).
```powershell
firebase deploy --only hosting
```
3. Open `https://YOUR_PROJECT_ID.web.app`, sign in, **Institutes → Seed** (enables Institute ✓ auto-verification).

### 4. Run / test
```powershell
flutter analyze
```
```powershell
flutter run --dart-define-from-file=.env
```
```powershell
cd rules_test; npm install; npm test
```

### 5. Release APK
Optional but recommended — your own signing key (keep it safe, never commit it):
```powershell
keytool -genkey -v -keystore $env:USERPROFILE\campuspool-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias campuspool
```
Create `android/key.properties`:
```
storePassword=...
keyPassword=...
keyAlias=campuspool
storeFile=C:\\Users\\YOU\\campuspool-release.jks
```
Build (without `key.properties` it falls back to the debug key):
```powershell
flutter build apk --release --dart-define-from-file=.env
```
Output: `build/app/outputs/flutter-apk/app-release.apk` (target SDK 36, 16 KB page-size aligned).

### 6. Publish for free
**GitHub Releases**
```powershell
git init; git add .; git commit -m "CampusPool MVP"
```
```powershell
gh repo create campuspool --private --source . --push
```
```powershell
gh release create v1.0.0 build/app/outputs/flutter-apk/app-release.apk --title "CampusPool 1.0.0" --notes "First MVP release"
```
**Firebase App Distribution** (testers get an install link by email):
```powershell
firebase appdistribution:distribute build/app/outputs/flutter-apk/app-release.apk --app YOUR_ANDROID_APP_ID --testers "friend@uni.edu.pk"
```
(`YOUR_ANDROID_APP_ID` is the `mobilesdk_app_id` in `android/app/google-services.json`.)
