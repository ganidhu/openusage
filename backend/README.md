# TokenCentral Sync Backend

Keeps your TokenCentral readings in sync and readable on the web. Three parts:

- `supabase/` — a Postgres schema and the `tokencentral-sync` edge function. The database grants the
  anon and authenticated roles nothing; the edge function verifies a GAK bearer token and serves
  only that user's own rows.
- `web/` — the React dashboard. Sign in with your GAK account (OIDC authorization code + PKCE),
  and it reads `/latest` and `/history` from the edge function.
- The macOS app pushes after every refresh once you sign in to Sync in Settings.

## One-time setup

### 1. Register the clients in GAK

In a checkout of `ganidhu/GAK`:

```bash
bun run app:register -- \
  --app tokencentral \
  --name "TokenCentral" \
  --client gak_tokencentral_desktop_v1 \
  --client-name "TokenCentral Desktop" \
  --type desktop \
  --device-auth \
  --remote
```

The web dashboard needs a separate OAuth web client — never reuse the device client id for it.
Registering the app in GAK's own tables covers the device flow; a browser client also needs a row
in Better Auth's `oauthClient` table with the dashboard's exact redirect URI (the deployed origin
plus `/`), since GAK's OIDC authorize endpoint falls back to that table for web clients. If your
GAK version doesn't have a registration path for that yet, insert it with the PKCE-only public
client shape GAK's dynamic registration uses.

### 2. Create the Supabase project

Create a project (the free tier is fine), then in this directory:

```bash
supabase link --project-ref YOUR-REF
supabase db push                    # applies supabase/migrations/ (or paste the migration into the SQL editor)
supabase functions deploy tokencentral-sync
```

Put the deployed function URL into `Sources/TokenCentral/Sync/UsageSyncClient.swift`
(`UsageSyncAuth.syncBaseURL`) and `web/src/config.ts` (or set `VITE_SYNC_BASE` at build time).

### 3. Deploy the web dashboard

Any static host works. Cloudflare Pages:

```bash
cd web
npm install
npm run build
wrangler pages deploy dist --project-name tokencentral
```

Set these env vars at build time when they differ from the defaults in `src/config.ts`:

- `VITE_GAK_BASE` — the GAK issuer, default `https://auth.ganidhu.com`
- `VITE_GAK_WEB_CLIENT_ID` — the web client registered in step 1
- `VITE_SYNC_BASE` — the edge function URL

## API

All endpoints take `Authorization: Bearer <gak token>` and, for device clients,
`X-GAK-Client-ID`. Web tokens verify through OIDC userinfo; device tokens verify through GAK's
`/v1/app/session`, which also checks the session-client binding and app grant.

- `POST /push` — `{device, accounts[]}`; upserts the device, each account, its latest lines, and
  any history days. Accounts missing from a device's push are deleted.
- `GET /latest` — the user's devices, accounts, and latest snapshots.
- `GET /history?days=30` — daily usage totals per account, newest last.
- `GET /health` — liveness.
