# Trackly Option B — Public Google OAuth Verification Guide

Follow these steps in order to publish Trackly so **anyone** can sign in with 1-click Google Sign-In safely.

---

## Step 1: Host Privacy Policy, Terms, and Homepage (`docs/`)

Google requires live public URLs on a domain you own or control:
1. Push your Trackly repository to GitHub (only when you are ready to finalize).
2. In your GitHub repo, open **Settings → Pages**:
   - **Source:** `Deploy from a branch`
   - **Branch:** `main`, folder: `/docs`
3. Your live URLs will be:
   - Homepage: `https://<your-github-username>.github.io/<repo>/`
   - Privacy Policy: `https://<your-github-username>.github.io/<repo>/privacy.html`
   - Terms of Service: `https://<your-github-username>.github.io/<repo>/terms.html`
4. Open [Google Search Console](https://search.google.com/search-console) and add your GitHub Pages URL prefix so Google verifies you control that site.

---

## Step 2: Build Release Versions

Trackly signs in with a Google **Desktop app** OAuth client and PKCE, and talks to Google's token endpoint directly. There is no server of our own in between.
Google treats a Desktop app's client secret as non-confidential (it cannot be kept secret inside an installed app), so it is fine for it to ship in the build; PKCE is what protects each sign-in.

Build public releases with your Client ID, Client Secret and the legal page URLs. Keep the values in the gitignored `secrets/dart_defines.json` and never commit them:
   ```powershell
   flutter build windows --release --dart-define-from-file=secrets/dart_defines.json
   flutter build apk --release --dart-define-from-file=secrets/dart_defines.json
   ```
   The file needs `TRACKLY_GOOGLE_CLIENT_ID`, `TRACKLY_GOOGLE_CLIENT_SECRET`, `TRACKLY_PRIVACY_URL` and `TRACKLY_TERMS_URL`.

> Before publishing on Google Play, also generate an Android upload keystore and update signing config in `android/app/build.gradle.kts` (currently set to `debug` signing for local builds).

---

## Step 3: Record the Required OAuth Verification Demo Video

Google reviewers strictly require an unlisted **YouTube video** showing:
1. Launching Trackly and clicking **Sign in with Google**.
2. Showing the browser **address bar** clearly displaying `client_id=<your client id>` (don't blur the URL bar).
3. Selecting a test Google account and clearly showing the **OAuth Consent Screen** listing:
   - Read-only Gmail (`gmail.readonly`)
   - App-created Google Drive files (`drive.file`)
4. Clicking **Allow**, returning to Trackly, running **Scan Emails**, and showing job applications appearing in Trackly (proving why read-only Gmail access is needed) plus Google Drive sync (`trackly_data.json`).

---

## Step 4: Submit in Google Cloud Console

1. Open [Google Cloud Console](https://console.cloud.google.com/) → **Google Auth Platform**:
2. **Branding**:
   - App name: `Trackly`
   - User support email + Developer contact email
   - App logo (upload icon)
   - App domain links: Homepage, Privacy Policy (`.../privacy.html`), Terms (`.../terms.html`)
   - Authorized domain: `<your-github-username>.github.io`
3. **Audience**:
   - Click **Publish app** (moves status from `Testing` to `In production`).
4. **Verification Center**:
   - Submit **Prepare for verification**:
     - Select `drive.file` (Sensitive) and `gmail.readonly` (Restricted).
     - Explain Trackly only reads job application emails inside the user's chosen scan window, stores state solely in `trackly_data.json` on the user's Drive, and lets users choose Basic Mode or their own AI key.
     - Paste your unlisted YouTube demo video link.
5. **Security Assessment (CASA)**:
   - Because `gmail.readonly` is a **Restricted Scope**, after initial Trust & Safety approval Google will direct you to complete a **CASA** (Cloud Application Security Assessment). Plan ahead: public verification for restricted Gmail scopes involves an annual third-party CASA assessment.
