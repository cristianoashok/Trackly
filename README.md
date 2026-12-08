# Trackly

**Trackly** is a simple, cross-platform job application tracker for **Windows** and **Android** (with **Flutter Web** structure ready for the future).

It signs in with your **Google account**, scans your **Gmail (read-only)** for job applications and company replies, updates the status next to each job (**Applied**, **Test**, **Interview**, **Offer**, **Rejected**), and keeps everything synced across devices via **Google Drive**.

---

## Key Features

- **Cross-Platform (Flutter):** One codebase for **Windows**, **Android**, and future **Web**.
- **Google Drive Sync:** Saves jobs, your scan start date, and email fingerprints to `trackly_data.json` in your Google Drive so your Windows PC and Android phone stay in sync automatically.
- **Smart Rolling Scan Window & Email Fingerprinting:**
  - **First Scan:** Asks *"When did you start applying?"* (one-time setup) and scans from that date through today.
  - **Every Next Scan:** Queries `(lastScanDate - 1 day)` through today (e.g., yesterday + today when run daily). Any email already fingerprinted (by SHA-256 + Gmail Message ID) is **skipped immediately** with zero duplicate work and zero wasted AI calls.
  - Fingerprints are synced via Google Drive, so emails scanned on Windows are automatically skipped on Android too.
- **Hybrid AI Reader:**
  - Lightweight pre-filter skips obvious non-job emails locally.
  - **Google Gemini (2.5 Flash)** reads candidate emails and extracts Company, Role, Status, and a 1-line summary (free tier available).
  - **Settings Provider List:** Lists **Google Gemini** (active), **ChatGPT (OpenAI)**, **Claude (Anthropic)**, **Copilot (GitHub Models / Azure OpenAI)**, and **Basic Mode (No AI keywords fallback)**.

---

## Building & Running (with Built-In 1-Click Google Login)

1. Copy `secrets/dart_defines.example.json` to `secrets/dart_defines.json` (this file is git-ignored so credentials never leave your machine) and fill in your Google OAuth Client ID and Secret.
2. Run or build with `--dart-define-from-file=secrets/dart_defines.json`:
   ```powershell
   flutter run -d windows --dart-define-from-file=secrets/dart_defines.json
   flutter build apk --release --dart-define-from-file=secrets/dart_defines.json
   ```
3. In the app, users simply tap **Sign in with Google** (1 click — no OAuth fields are shown), then optionally pick their preferred AI model (**Google Gemini**, **ChatGPT**, **Claude**, **Copilot**, or **Basic Mode**) and paste their own API key.

### Letting Other Users Sign In
- **Up to 100 test users (free, instant):** In [Google Cloud Console](https://console.cloud.google.com/) → **Google Auth Platform → Audience**, keep status in **Testing** and add their Gmail addresses under **Test users**.
- **Public release (everyone):** Switch **Audience** to **In production**, verify a domain with Privacy Policy & Terms of Service, and submit `gmail.readonly` + `drive.file` for **Google OAuth App Verification** (note: `gmail.readonly` is a restricted scope requiring Google review + CASA security assessment). Also use an **Android OAuth Client ID** (SHA-1) or backend auth proxy so a Desktop `client_secret` is never shipped in public binaries.

---

## Running Trackly in Android Studio

1. Open **Android Studio** → **Plugins** → install the **Flutter** plugin (if not already installed).
2. Open the `Trackly` folder in Android Studio.
3. Select your target device (**Windows (desktop)** or your **Android phone / emulator**) and click **Run ▶**.

> **Windows Tip:** Building Flutter plugins on Windows requires Windows **Developer Mode** enabled (`Settings → System → For developers → Developer Mode`).
