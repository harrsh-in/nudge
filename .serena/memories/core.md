# Nudge

Three folders: `api/`, `mobile/` and `web/`.

- Product rules: `mem:product`
- Every tested case and its source: `docs/test-matrix.md`
- Look and behaviour of the app: `mem:ui`
- Reminders, alarms and overview: `mem:notifications`
- Project, releases, git and names: `mem:decisions`
- Technical decisions of the app (database, packages, widget, tests): `mem:mobile`
- PostHog, consent, privacy policy: `mem:usage_data`
- Web pages, hosting, deploy, backups, API setup, secrets: `mem:server`
- Sign-up, login, passwords, sessions, logout, blocking, Play Integrity: `mem:accounts`
- Sync between phone and server, both sides: `mem:sync`
- Current screens and components: `docs/visual-design.md`
- Release steps: `docs/release.md` for the app, `docs/api-release.md` for the server. Daily work on the server: `docs/server.md`
- Store texts and release notes: `docs/play-store/`

## Folders

- `mobile/`: Flutter Android app, offline first.
- `api/`: Fastify, PostgreSQL, Redis, Drizzle, better-auth. Accounts, purchases, sync and the forced update. Every app asks `/app-config`. The rest is called only from the account pages and the paywall, and for a logged-in user.
- `web/`: the pages of `https://nudge.harrsh.com`, plain HTML and CSS.

## Scripts

`README.md` lists them. `scripts/seed.sh`, `scripts/e2e.sh` and `scripts/phone-test.sh` erase the data of the app on the connected phone without asking.
