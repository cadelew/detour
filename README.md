# Detour

Local Berkeley slice: a native iOS 17+ app talking to a TypeScript/Hono API. This is a development build with persona login, an embedded PostgreSQL database, and no production auth, HTTPS, or cloud services.

## Requirements

- Node.js 22 and npm
- Xcode 16+ with an iOS 17+ simulator (this repo was planned against Xcode 26)
- XcodeGen

Do not point the API at an arbitrary existing database. Local `npm run dev` uses persistent embedded PostgreSQL under `server/.local/` unless you explicitly set `DATABASE_URL`.

## API

```bash
cd server
npm ci
npm run typecheck
npm test
npm run dev
```

`npm run dev` sets `DETOUR_MODE=local`, binds `127.0.0.1:8787`, auto-migrates, and serves:

- Health: `GET http://127.0.0.1:8787/v1/health`
- Simulator base URL: `http://127.0.0.1:8787/v1`

Personas `alex`, `sam`, and `jo` sign in through `POST /v1/dev/login` with `{ "persona": "alex", "adult": true }`. Adult false returns `403 age_required` and creates nothing. The first successful login creates the account; later logins recover it until `DELETE /v1/account`.

`/v1/dev/login` exists only with `DETOUR_MODE=local` or `test`.

### Production

`npm start` runs with `DETOUR_MODE=production` and needs the settings in [server/.env.example](server/.env.example). It stops at startup if one is missing.

- The app signs in with Supabase Auth and sends that access token as the bearer token. The server checks it against the project's public signing keys, so the project must use asymmetric JWT signing keys, not the legacy shared secret.
- After each sign-in the app calls `POST /v1/auth/session` with `{ "adult": true }`. The first call creates the account and it returns `Me`.
- `DELETE /v1/account` deletes the Supabase user, then the Detour data.
- Migrations run on start. Every table gets row level security with no policies, so Supabase's public API can't read it.

### Real Postgres (optional)

Use only a disposable PostGIS database you created for this project:

```bash
cd server
DATABASE_URL=postgres://USER:PASS@127.0.0.1:5432/detour_test DETOUR_MODE=local npm run migrate
DATABASE_URL=postgres://USER:PASS@127.0.0.1:5432/detour_test npm run test:pg
```

If `DATABASE_URL` is set, the process uses real Postgres or fails. It never falls back to the embedded database. `.pg.sql` migrations, including PostGIS, run only on real Postgres.

## iOS

Start the API first, then generate and build the app:

```bash
cd ios
xcodegen generate
xcodebuild -project Detour.xcodeproj -scheme Detour -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Open `Detour.xcodeproj` in Xcode and run the Detour scheme on an available iOS Simulator. Debug builds talk to `http://127.0.0.1:8787/v1`. Everything else needs three values in `ios/project.yml`, and shows "Detour can't start" without them:

- `DETOUR_SUPABASE_KEY`: the project's publishable key, never the secret one.
- `DETOUR_API_URL`: the live server over HTTPS, ending in `/v1`.
- `DEVELOPMENT_TEAM`: the Apple Team ID, for signing.

Apple sign-in also needs the Sign in with Apple capability on the `app.detour.ios` App ID, and `app.detour.ios` listed under Client IDs for the Apple provider in Supabase.

Onboarding is a seven-screen story, then the same persona login and profile APIs as the server. Photos stay on device unless someone hangs one in a crew den.

## Checks

Backend CI runs `npm ci`, `npm run typecheck`, and `npm test` in `server/`. Postgres/`test:pg` is skipped unless a disposable `DATABASE_URL` is supplied.

Ordinary iOS tests do not need the API. `LiveAPISmokeTests` and `OnboardingFlowUITests` skip unless the isolated smoke server is running on `127.0.0.1:18787` with `X-Detour-Smoke: isolated-pglite`. They never use `127.0.0.1:8787` or `server/.local/`.

```bash
cd ios
xcodegen generate
xcodebuild -project Detour.xcodeproj -scheme Detour -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
```

## Isolated iOS smoke

This starts an ephemeral in-memory PGlite API on loopback port **18787**, stamps `X-Detour-Smoke: isolated-pglite`, runs the live Swift client smoke, restarts a clean database, then runs the UI smoke. It refuses `DATABASE_URL` and does not touch the normal `npm run dev` database.

```bash
./scripts/run-ios-isolated-smoke.sh
```

To keep the isolated server up yourself:

```bash
cd server
npm run smoke
# http://127.0.0.1:18787/v1
```

Debug simulator builds still default to `http://127.0.0.1:8787/v1`. Only a Debug simulator launch argument `-DetourAPIBaseURL http://127.0.0.1:18787/v1` can point the app at the isolated smoke port.
