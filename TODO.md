# Trackly — To-Do List

## Completed
- [x] **Direct Google sign-in, no token broker** — Removed the Cloudflare OAuth token broker; Trackly exchanges tokens with Google directly (Desktop client + PKCE), so no server of ours ever sees a user's tokens.
- [x] **1-click Google Sign-In & hidden OAuth credentials** — Bundled OAuth support via `--dart-define-from-file=secrets/dart_defines.json` (plus Android Studio / VS Code run configs), zero OAuth fields in Settings, and write-only user-selected AI API keys.
- [x] **Option B codebase & legal prep** — Public `/docs` pages (Homepage, Privacy Policy, Terms), in-app Privacy links.
- [x] **Better job list controls & auto Drive sync** — Edit company/role, merge duplicate job cards safely across Drive sync (tombstones), sort options (Latest Update, Priority First, Active First, Date Applied, Company A–Z), and automatic Google Drive sync on every email scan.
- [x] **Auto-scan, Stop Scan, Priority tracking & 30-day Delete Bin** — Top Scan/Stop toggle preserving progress, configurable Auto-Scan interval in minutes, Priority filter tab (keeping rejected priority alerts visible), tap-to-open Timeline/Status/Notes with rejection email evidence line, long-press action popup, 30-day Delete Bin with recovery/purge, and removed Preview / manual Add Job / Drive icon clutter.
- [x] **Front card redesign, Simple Company Info, Status Dropdown & Drive Data Removal** — Official company logos + clean Company/Role + Status/Date front cards (removed swipe-down refresh, home summary box, and card briefing), Status dropdown in details sheet, simple plain-English About Company card (overview, HQ, size, stock share price & revenue/profit when public), and option in Settings to delete saved Trackly data from Google Drive.
- [x] **Deadlines, Recruiter & Portal Links, Funnel Stats & Android Background Alerts** — Automatically extract interview/test deadlines, Zoom/Meet/test links, recruiter contacts, and portal URLs (`InsightsScreen` + `JobDetailSheet`), show application funnel & response rate metrics (`Stats & Deadlines`), and run headless Android `WorkManager` periodic scans with `POST_NOTIFICATIONS` alerts for Interviews, Tests, Offers, and Priority Rejections.
- [x] **Full accuracy review across scanned job emails** — Preserve HTML line breaks/entities and head+tail content across long ATS emails, skip purely outgoing `SENT` messages, filter talent-network/survey/LinkedIn-digest noise, harden polite-rejection rules (`classifyWithRules` + AI prompts) and domain sanitization, keep distinct roles at the same company separate while matching generic-role updates, and prevent later emails from demoting higher statuses (`Interview`/`Offer`/`Rejected` -> `Applied`).
- [x] **Wire additional AI providers** — Connected **ChatGPT (OpenAI)**, **Claude (Anthropic)**, and **Copilot (GitHub Models / Azure OpenAI)** alongside Google Gemini with model fallbacks, unified JSON prompts, and clear provider-specific auth/credit/rate-limit errors.

## Up Next (Polish App First)
- [ ] **Error analogy — anticipate potential app errors** — Audit what errors we could anticipate across the app (network drops, token expiry, Drive merge conflicts, Gmail/AI quota limits, malformed emails, background interrupts) and harden recovery & messages.
- [ ] **Enable Web version** — Wire Google Sign-In for Flutter Web (Chrome/Edge) so Trackly runs seamlessly in a browser too.
- [ ] **Test release builds with hidden OAuth** — Verify Windows release build and Android release APK with `--dart-define-from-file=secrets/dart_defines.json`.

## End-User Ideas & High-Value Features
- [ ] **Follow-up nudges for silent applications** — Highlight applications that have had no reply for 14+ days so users know when to follow up or move on.
- [ ] **Export jobs (CSV / Excel)** — One-tap export of all jobs, dates, statuses, and notes for career counseling, unemployment tracking, or spreadsheets.

## Final Launch Stage (After App Is Fully Polished)
- [ ] **Testing mode (free meanwhile)** — Add any testers' Gmail addresses (like `ashoknathmuthuppandy96@gmail.com`) under Google Cloud **Audience → Test users** (free for up to 100 users).
- [ ] **Public Google OAuth Verification (Option B)** — Push final repo to GitHub, enable GitHub Pages on `/docs` + verify in Search Console, configure Android release keystore, record final app YouTube demo video, and submit Verification Center + CASA review.
