# Active Milestone: Full Browser Baseline Restoration

Status: completed by the milestone commit containing this document.

## Objective

Restore the complete accepted local Chromium baseline without mocking secure Artwork access,
weakening Storage controls, or persisting a service-role credential.

## Root cause and resolution

The application and PostgreSQL secure-access contracts were correct. Playwright targeted an
externally launched Next process whose environment lacked `SUPABASE_SERVICE_ROLE_KEY`, so the
server-only Storage client failed closed before resolver or signing work. The generic redacted
browser failure was therefore expected, but the launch path was incomplete.

`npm run test:acceptance` now owns the local acceptance lifecycle. It reuses the existing strict
local-Supabase guard, obtains the service-role key transiently from `supabase status`, bootstraps
the disposable local Owner, starts Next on exact loopback, and runs Chromium. The key exists only
in bootstrap and server environments; Playwright never receives it. The launcher refuses an
occupied port, never prints or persists credentials, redacts unexpected failures, and terminates
children on success, failure, `SIGINT`, or `SIGTERM`.

## Acceptance

The complete ten-test Chromium suite passes through authenticated workspace smoke, responsive
Client Operations, Paid Sale, Artwork request/private upload/version/revision/approval/print
release, real secure signed access, Production Package, printer submission, fulfillment,
closeout, Campaign completion, Renewal, and recurring Client Service completion. The previously
blocked secure popup opens against the real local loopback Storage signed URL while private
locators and the transient URL remain absent from persistent browser state.

## Out of scope

No application workflow, database contract, Storage authorization, signed-URL validation, HTTP
exception, or production environment behavior changed. The runner is local-only test
orchestration and cannot target a remote Supabase instance.
