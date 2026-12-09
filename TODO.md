# Trackly — To-Do List

## Completed
- [x] **1-click Google Sign-In & hidden OAuth credentials** — Bundled OAuth support via `--dart-define-from-file=secrets/dart_defines.json` (plus Android Studio / VS Code run configs), zero OAuth fields in Settings, and write-only user-selected AI API keys.
- [x] **Option B codebase & legal prep** — Public `/docs` pages (Homepage, Privacy Policy, Terms), in-app Privacy links, and Cloudflare OAuth token-broker template (`deploy/cloudflare_oauth_worker.js`).

## Up Next (Polish App First)
- [ ] **Better job list controls** — Edit company name/role, merge duplicate job entries, sort options (newest update, date applied, A–Z, active first), and pull-to-refresh on the job list.
- [ ] **Full accuracy review** — Check all 34+ scanned job applications to fine-tune any missed replies, statuses, or company-name edge cases.
- [ ] **Auto-scan & UI polish** — Optional auto-scan on app open, smoother feedback, and narrow/desktop layout refinements.
- [ ] **Wire additional AI providers** — Connect **ChatGPT (OpenAI)**, **Claude (Anthropic)**, and **Copilot (GitHub Models / Azure OpenAI)** alongside Google Gemini.
- [ ] **Error analogy — anticipate potential app errors** — Audit what errors we could anticipate across the app (network drops, token expiry, Drive merge conflicts, Gmail/AI quota limits, malformed emails, background interrupts) and harden recovery & messages.
- [ ] **Enable Web version** — Wire Google Sign-In for Flutter Web (Chrome/Edge) so Trackly runs seamlessly in a browser too.
- [ ] **Test release builds with hidden OAuth** — Verify Windows release build and Android release APK with `--dart-define-from-file=secrets/dart_defines.json`.

## Final Launch Stage (After App Is Fully Polished)
- [ ] **Testing mode (free meanwhile)** — Add any testers' Gmail addresses (like `ashoknathmuthuppandy96@gmail.com`) under Google Cloud **Audience → Test users** (free for up to 100 users).
- [ ] **Public Google OAuth Verification (Option B)** — Push final repo to GitHub, enable GitHub Pages on `/docs` + verify in Search Console, deploy `deploy/cloudflare_oauth_worker.js`, configure Android release keystore, record final app YouTube demo video, and submit Verification Center + CASA review.
