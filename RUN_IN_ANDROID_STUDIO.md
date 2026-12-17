# Run CampusPool in Android Studio

This guide gets CampusPool running on your PC and on an Android phone or emulator in about 20–30 minutes (most of that is downloads). It is already connected to the live Firebase and Supabase backends, so you do **not** need to create any accounts or keys.

---

## 1. What you need

| Tool | Version | Where |
|---|---|---|
| Android Studio | Latest stable | https://developer.android.com/studio |
| Flutter SDK | **3.47 or newer** (stable channel, Dart 3.13+) | https://docs.flutter.dev/get-started/install/windows/mobile |
| Disk space | ~10 GB free | SDK, Gradle cache and NDK download on first build |

> **Windows tip:** unzip the project to a **short path without spaces**, e.g. `D:\CampusPool`. Very long paths (like inside Downloads or Desktop sub-folders) can make the Android native build fail with *"The filename or extension is too long"*.

---

## 2. One-time setup

### 2.1 Install Flutter
1. Download the Flutter SDK zip and extract it to e.g. `C:\src\flutter` (no spaces in the path).
2. Add `C:\src\flutter\bin` to your **Path** (Windows search → "Edit environment variables for your account" → `Path` → **New**).
3. Open a new PowerShell and run:
   ```powershell
   flutter --version
   ```
   It must show **3.47** or newer. If older, run `flutter upgrade`.

### 2.2 Install Android Studio + SDK
1. Install Android Studio and open it once; let the setup wizard install the **Android SDK**.
2. **More Actions → SDK Manager**:
   - **SDK Platforms** tab: tick **Android 17 (API 37)** *(the app compiles against API 37)*.
   - **SDK Tools** tab: tick **Android SDK Command-line Tools** and **Android SDK Build-Tools**. Click **Apply**.
3. **More Actions → Plugins → Marketplace**: install **Flutter** (it also installs **Dart**). Restart Android Studio.

### 2.3 Accept licences and check everything
```powershell
flutter doctor --android-licenses
flutter doctor
```
Type `y` for each licence. `flutter doctor` should show ✓ for **Flutter**, **Android toolchain** and **Android Studio**. (Chrome / Visual Studio warnings don't matter for Android.)

---

## 3. Open the project

1. Unzip `CampusPool.zip` to a short path, e.g. `D:\CampusPool`.
2. Android Studio → **Open** → select the `CampusPool` folder (the one containing `pubspec.yaml`).
3. If asked, set the Flutter SDK path to where you installed Flutter (e.g. `C:\src\flutter`) and click **Trust Project**.
4. When the banner says **"Pub get has not been run"**, click **Get dependencies** — or in the Android Studio terminal:
   ```powershell
   flutter pub get
   ```

---

## 4. Run it

### Pick a device
- **Real phone (recommended):** Settings → About phone → tap **Build number** 7 times → back to Settings → **Developer options** → enable **USB debugging**. Plug in via USB and accept the "Allow USB debugging?" prompt.
- **Emulator:** **Device Manager** (phone icon on the right) → **Create Virtual Device** → Pixel 8 → a **Google Play** system image (API 34+) → Finish → ▶ start it.

### Press Run
1. In the top toolbar, select the run configuration **CampusPool** (already included — it passes the backend settings from `.env`).
2. Select your device in the device dropdown.
3. Click the green **▶ Run** button.

The **first build takes 5–15 minutes** (Gradle and the Android NDK are downloaded once). Later runs take seconds, and **Hot Reload** (⚡ or `r` in the console) updates the app instantly while you edit code.

> **Important:** if you create your own run configuration or use the command line, you must pass the backend settings, otherwise photo uploads won't work:
> ```powershell
> flutter run --dart-define-from-file=.env
> ```
> Without it the app still runs, but shows "Storage not configured" when uploading documents.

---

## 5. Build an APK to install on any phone

```powershell
flutter build apk --release --dart-define-from-file=.env
```
The file is created at `build\app\outputs\flutter-apk\app-release.apk`. Copy it to a phone and open it to install.

> Your build is signed with a *debug* key, so it cannot install **over** the official CampusPool release (and vice-versa). Uninstall one before installing the other.

---

## 6. Using the app

1. **Sign up** with your email and a password (a university email such as `@comsats.edu.pk` or `@nu.edu.pk` gets the *Institute ✓* badge automatically).
2. Open the **verification email** and tap the link, then tap **I've verified** in the app. *(Check Spam if it's not in your inbox.)*
3. Complete **Verification**: student ID front/back, then a live selfie. Drivers also add licence and vehicle details. An admin reviews these on the admin panel.
4. Once verified you can **book seats** (riders) or **offer rides** (drivers).

---

## 7. Project layout

```
lib/
  main.dart                 App start-up (Firebase, Supabase, notifications)
  app/                      Router (access gating) and app shell
  core/                     Theme, motion/springs, Liquid Glass widgets, config, institutes list
  models/                   User, ride, booking, verification models
  services/                 Firebase / Supabase / location / safety logic
  providers/                Riverpod state
  features/                 Screens: auth, discover (map), rides, safety (SOS/live), verification, profile
admin_web/                  Admin review panel (static site on Firebase Hosting)
firestore.rules             Database security rules (who can book / post / verify)
database.rules.json         Realtime Database rules (live driver location)
supabase/                   Storage bucket + policies SQL
rules_test/                 Automated tests for the security rules
.env                        Backend settings (Supabase URL + public key) used by the run config
```

The Firebase / Supabase keys included here are **public client keys** — they're meant to ship inside the app. The data is protected by the security rules, not by hiding these keys.

---

## 8. Troubleshooting

| Problem | Fix |
|---|---|
| `The filename or extension is too long` | Move the project to a short path like `D:\CampusPool` and run `flutter clean`. |
| `requires Android SDK version 37` / `compileSdk 37` | SDK Manager → SDK Platforms → install **API 37**. |
| `NDK ... did not have a source.properties file` / malformed NDK | Delete the folder named in the error under `...\Android\Sdk\ndk\` and run again; it re-downloads. |
| `There is not enough space on the disk` | Free at least 10 GB on the drive with your user folder (Gradle cache lives in `%USERPROFILE%\.gradle`). |
| `Unsupported class file major version` / Java errors | Android Studio → Settings → Build Tools → Gradle → **Gradle JDK** = *jbr-21* (Android Studio's built-in JDK). |
| Flutter version error (`requires SDK version ^3.13`) | `flutter upgrade` (needs Flutter 3.47+). |
| Map is blank | Check internet; OpenStreetMap tiles need a connection. |
| Uploads fail with "Storage not configured" | You ran without `--dart-define-from-file=.env` — use the **CampusPool** run configuration. |
| Verification email link shows an error | Make sure you're on this code (v1.0.1+); tap **Resend email** in the app. |
| Gradle sync stuck | **File → Invalidate Caches → Invalidate and Restart**, then `flutter clean` and `flutter pub get`. |
