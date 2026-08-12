# Project Atlas

Atlas is a Next.js 16 and Supabase application for organization-scoped advertiser, campaign, finance, production, operational-attention, and Human Task workflows.

The current application includes Client identity/resources, a service catalog, the Client Service engagement foundation, deterministic Service Obligation schedules, due Service Obligation Occurrences with terminal human-resolution evidence, advertiser and campaign management, controlled financial satisfaction, production release/package/printer handoff, the role-safe Operations Command Center, and durable Human Tasks. Sensitive mutations execute through narrow transactional RPCs with trusted actor resolution and operation-evidence replay where required. Client Service, Service Obligation, and Occurrence domains currently have server-only read/action boundaries but no React UI.

## Setup

Copy `.env.example` to `.env.local` and configure `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, and server-only `APP_URL` (for example `http://localhost:3000`). `APP_URL` is the sole source for the approved `/auth/callback` URL; request headers and form fields are not trusted. Configure the same callback in Supabase Auth.

```bash
npm install
npm run dev
```

The application implements email/password authentication, protected Server Component routes, Server Actions, explicit persistent active-organization selection, role-aware UI, RLS, and secured transactional RPCs. Apply migrations through the documented local Supabase workflow and never expose a service-role key.

## Database tests

With a local Supabase CLI environment available (these commands reset only the local database):

```bash
npx supabase start
npx supabase db reset
npx supabase test db supabase/tests/atlas_security_test.sql
```

Do not link or push merely to run local tests.

These behavioral pgTAP tests require a running local Supabase database. True multi-session races are outside pgTAP's single-session transaction and use the local integration harness instead. The harness discovers the running Supabase stack through the CLI, rejects non-loopback API URLs, creates a disposable Auth user, signs in through the anon client, and onboards the user's organization through the application RPC:

```bash
npm run test:concurrency
```

PowerShell:

```powershell
npm.cmd run test:concurrency
```

`SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` may be supplied explicitly for a local stack; omitted values come from `supabase status`. The harness embeds and prints no credentials, uses the service role only for disposable local Auth-user administration, verifies committed authorization state before every race, and removes all Auth and database fixtures in `finally` after success or failure. It is excluded from `npm test`.

## Runtime smoke gate

For a local authenticated browser check of Atlas Core, start Supabase and the app, then run the smoke gate:

```bash
npx supabase start
npm run dev:bootstrap-owner
npm run dev -- --port 3001 --hostname 127.0.0.1
npm run test:smoke
```

If the local database has been reset, rerun `npm run dev:bootstrap-owner` before the smoke gate. The smoke test uses the real `/login` UI with the local Owner account and verifies the authenticated shell plus the core routes listed above. No development pass should be considered accepted after R1 unless this browser gate passes.

## Quality checks

```bash
npm run lint
npx tsc --noEmit
npm test
npm run build
git diff --check
```

## First-slice limitations

The Advertiser portal, externally verified delivery evidence, pricing/billing/Client Operations UI, Service Obligation Task relations or operational attention, occurrence assignment, external automation, delivery-attempt APIs, commission transfer, managed printer/vendor services, automated attention-to-Task conversion, Task reopen, and generic `system_handled`/`waiting_external` workflow taxonomy remain deferred. Business history, Client Service/Obligation/Occurrence evidence, and Task evidence have no direct client delete path.
