---
title: CORS and Security
---

# CORS and security

No CORS plugin is used: the only client is the Flutter app, not a browser. It sends no `Origin`, so auth for it is by token. Better Auth checks the `Origin` of browsers for `/api/auth/*`.

## Rules

- A new path that works without a session, or can lock out or erase an account, goes into `provenPaths` (`src/modules/auth/auth.ts`).
- The API serves no HTML.
- Auth responses use no-store.
- Rate limiting: use `@fastify/rate-limit` in the plugin of the routes, counted per user (`src/modules/sync/sync.routes.ts`). `/api/auth` has the limits of Better Auth.
- Trust `request.ip` only when `trustProxy` is set correctly.
- Never put secrets in query strings.
