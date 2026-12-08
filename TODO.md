# Trackly — To-Do List

## Completed
- [x] **1-click Google Sign-In & hidden OAuth credentials** — Bundled OAuth support via git-ignored `--dart-define-from-file=secrets/dart_defines.json`, zero OAuth Client ID/Secret fields or dropdowns in Settings, and write-only user-selected AI API keys.

## Up Next (Prioritized Backlog)
- [ ] **Test building/running with the hidden OAuth** — Verify Windows and Android release APK builds with `--dart-define-from-file=secrets/dart_defines.json` launch directly into 1-click Google Sign-In.
- [ ] **Option B Google OAuth submission (external console steps)** — Enable GitHub Pages on `/docs`, deploy `deploy/cloudflare_oauth_worker.js`, record scope demo video, and submit Google Cloud OAuth Verification + CASA review.
- [ ] **Better job list controls** — Edit company name/role, merge duplicate job entries, sort options (newest update, date applied, A–Z, active first), and pull-to-refresh on the job list.
- [ ] **Auto-scan & optional Drive AI preferences** — Optional auto-scan on app open (keeping each user's AI key private).
- [ ] **Enable Web version** — Wire Google Sign-In for Flutter Web (Chrome/Edge) so Trackly runs seamlessly in a browser too.
- [ ] **Wire additional AI providers** — Connect **ChatGPT (OpenAI)**, **Claude (Anthropic)**, and **Copilot (GitHub Models / Azure OpenAI)** in addition to Google Gemini.
- [ ] **Full accuracy review** — Check all 34+ scanned job applications to fine-tune any missed replies, statuses, or company-name edge cases.
