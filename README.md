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

## 5-Minute Setup Guide (Non-Developer Friendly)

### Step 1: Get a Free Google OAuth Client ID (for Gmail + Drive Sync)
1. Go to [Google Cloud Console](https://console.cloud.google.com/) and create a new project named **Trackly**.
2. Go to **APIs & Services → Library**, search for and **Enable** both:
   - **Gmail API**
   - **Google Drive API**
3. Go to **APIs & Services → OAuth consent screen**:
   - Choose **External** → Create.
   - Fill in App Name (`Trackly`) and your email.
   - Under **Test users**, add your own Gmail address (this lets you use your personal app immediately without waiting for public Google verification).
4. Go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**:
   - Application type: **Desktop app** (works for both Windows and Android loopback OAuth!).
   - Copy the **Client ID** and **Client Secret**.
5. Open Trackly → **Settings**, paste your **Client ID** and **Client Secret**, and tap **Sign in with Google**.

### Step 2: Get a Free Gemini API Key
1. Go to [Google AI Studio](https://aistudio.google.com/apikey) and sign in with Google.
2. Click **Create API Key** and copy it.
3. Open Trackly → **Settings → AI Email Reader**, choose **Google Gemini**, paste the key, and tap **Save API Key**.

*(Don't have an API key yet? Choose **Basic Mode (No AI)** in Settings to use built-in keyword matching.)*

---

## Running Trackly in Android Studio

1. Open **Android Studio** → **Plugins** → install the **Flutter** plugin (if not already installed).
2. Open the `Trackly` folder in Android Studio.
3. Select your target device (**Windows (desktop)** or your **Android phone / emulator**) and click **Run ▶**.

> **Windows Tip:** Building Flutter plugins on Windows requires Windows **Developer Mode** enabled (`Settings → System → For developers → Developer Mode`).
