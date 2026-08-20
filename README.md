# Project Atlas

Atlas is a Next.js 16 and Supabase application for organization-scoped advertiser, campaign, finance, production, operational-attention, and Human Task workflows.

The current application includes Client identity/resources, a service catalog, Client Service administration, deterministic Service Obligation schedule administration, explicit due-occurrence materialization and terminal resolution, deliberate occurrence-to-Task handoff, advertiser and campaign management, controlled financial satisfaction, production release/package/printer handoff, the role-safe Operations Command Center, and durable Human Tasks. Sensitive mutations execute through narrow transactional RPCs with trusted actor resolution and operation-evidence replay where required.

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

## Browser acceptance gate

Start local Supabase, then use the owned acceptance launcher:

```bash
npx supabase start
npm run test:acceptance
```

The launcher refuses an occupied app port or non-loopback Supabase, reads the service-role key transiently from Supabase CLI's ignored local runtime secret set, verifies local Auth health, and injects it only into local fixture bootstrap and the owned Next server. It never prints or writes the key, and the Playwright process does not receive it. The launcher stops its server on success, failure, or interruption and runs the complete real Chromium suite by default. Pass a focused spec after `--` when diagnosing, for example `npm run test:acceptance -- e2e/atlas-runtime-smoke.spec.ts`.

No development pass is accepted unless the complete browser gate covers Paid Sale, Artwork revision and secure access, Production Package, printer submission, fulfillment, closeout, Renewal, and Client Service operations.

## Quality checks

```bash
npm run lint
npx tsc --noEmit
npm test
npm run build
git diff --check
```

## First-slice limitations

The Advertiser portal, externally verified delivery evidence, pricing/billing, service-domain operational attention, occurrence assignment, external automation, delivery-attempt APIs, commission transfer, managed printer/vendor services, automated attention-to-Task conversion, Task reopen, and generic `system_handled`/`waiting_external` workflow taxonomy remain deferred. Business history, Client Service/Obligation/Occurrence evidence, and Task evidence have no direct client delete path.
