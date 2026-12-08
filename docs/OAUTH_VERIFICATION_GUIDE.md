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

## Step 2: Deploy the Public OAuth Broker (No Client Secret in Public Builds!)

Never put a Desktop `client_secret` inside a public Windows `.exe` or Android `.apk` you give to other people.
Instead, Trackly includes a tiny 60-line auth broker ([deploy/cloudflare_oauth_worker.js](../deploy/cloudflare_oauth_worker.js)) that keeps `client_secret` encrypted on Cloudflare:

1. Create a free [Cloudflare Workers](https://workers.cloudflare.com/) Worker (e.g., `trackly-oauth-broker`).
2. Paste the contents of `deploy/cloudflare_oauth_worker.js` and deploy it.
3. In the Worker's **Settings → Variables & Secrets**, add:
   - `GOOGLE_CLIENT_ID` = your Google Desktop OAuth Client ID
   - `GOOGLE_CLIENT_SECRET` *(Secret)* = your Google Desktop OAuth Client Secret
4. Build public releases with **only** your Client ID + Worker URL + Legal URLs (zero `client_secret` in the app!):
   ```powershell
   flutter build windows --release `
     --dart-define=TRACKLY_GOOGLE_CLIENT_ID="YOUR_CLIENT_ID.apps.googleusercontent.com" `
     --dart-define=TRACKLY_OAUTH_PROXY_URL="https://trackly-oauth-broker.your-subdomain.workers.dev/token" `
     --dart-define=TRACKLY_PRIVACY_URL="https://<user>.github.io/<repo>/privacy.html" `
     --dart-define=TRACKLY_TERMS_URL="https://<user>.github.io/<repo>/terms.html"

   flutter build apk --release `
     --dart-define=TRACKLY_GOOGLE_CLIENT_ID="YOUR_CLIENT_ID.apps.googleusercontent.com" `
     --dart-define=TRACKLY_OAUTH_PROXY_URL="https://trackly-oauth-broker.your-subdomain.workers.dev/token" `
     --dart-define=TRACKLY_PRIVACY_URL="https://<user>.github.io/<repo>/privacy.html" `
     --dart-define=TRACKLY_TERMS_URL="https://<user>.github.io/<repo>/terms.html"
   ```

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
