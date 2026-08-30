# Controlled Pilot Hosted-Preview Release Packet

## Recommendation

**GO WITH EXPLICIT CONDITIONS** for one carefully selected real Client in the private controlled
preview. This is not a production release or a general-availability claim.

The Client and named operators must have approved private-preview access, understand that delivery
is in-app only, retain source records outside this disposable environment, and operate under the
named incident owner with active manual health monitoring and the rehearsed bounded rollback. Sites
Studio is not part of this release and no live website source should be represented as enabled
unless it is separately provisioned through the accepted signed-source contract.

## Accepted Candidate

- Starting product baseline: `38695f357ed278fd58366369cf4daf96f462b97a`.
- Release branch: `release/controlled-pilot-preview-v1`.
- Application candidate: `b7f34a141bf166774c5d7debc9812b1bb900ec06`.
- Exact accepted deployment: `https://atlas-controlled-pilot-preview-4d9u30wju.vercel.app`.
- Stable private alias: `https://atlas-controlled-pilot-preview-pilot.vercel.app`.
- Release schema: `202609120001` / `atlas-controlled-pilot-preview-v1`.
- Application host: private Vercel Preview with Require Log In enabled.
- Database: dedicated disposable nonproduction Supabase preview project.
- Notifications: `in_app_only`.
- Production readiness: `false`.

The stable alias resolves to the accepted deployment. Anonymous browser access redirects to the
Atlas sign-in page only after the Vercel private-access boundary. The no-store readiness endpoint
returns HTTP 200 with exactly `status=ready`, the fixed release identifier,
`environment=hosted_preview`, `notificationDelivery=in_app_only`, and
`productionReady=false`. Remote migrations are exact through `202609120001`.

Migration `202609120001_hosted_preview_release_contract.sql` adds only a fixed release-capability
read function. It is security-definer, executable only by `service_role`, and returns no tenant,
credential, provider, URL, operation, or production-readiness data. Anonymous and authenticated
roles remain denied, and no business aggregate or database-authority boundary is changed.

## Hosted Pilot Evidence

The complete Chromium managed-service journey passed against the protected deployment and linked
preview database: 1 test in 6.4 minutes, with the browser journey itself completing in 6.0 minutes.
It proved managed Client provisioning, timezone and module selection, provider relationship and
operator assignment, separate Client Owner invitation acceptance, Client Home, Ed25519 trusted
source provisioning, signed intake and exact replay, Lead follow-up, qualification and conversion,
Won Client linkage, onboarding decisions, Playbook handoff, Service obligations, Client Request
collaboration, recurring delivery, reporting, notifications, revocation, immediate access denial,
and immutable history.

The journey and authoritative database/application suites cover unauthorized operators, wrong
selected Organization, changed replay, disabled and revoked sources and relationships, stale
versions, request conflicts, invitation failures, report replay, notification transitions, and
concurrent command attempts. Failures are coarsened, preserve database authority, and create no
partial or duplicate business evidence.

Fixture cleanup ran after the hosted journey. An independent remote audit found zero fixture residue
across every public base table with `organization_id`, Auth users, Auth identities, Organizations,
Profiles, Storage, and managed-service evidence: `0|0|0|0|0|0`. Temporary Vercel automation bypass
secrets were removed after use; revoked values returned HTTP 302 rather than application access.

## Rollback And Validation

Rollback rehearsal deployed exact prior commit `a522c33af011fbef4a9b5047025aa3dee6afb968`
as a separate protected Preview at
`https://atlas-controlled-pilot-preview-8c93gez2j.vercel.app`. The stable alias was never moved and
continued to resolve to the accepted candidate with healthy status. The temporary rollback bypass
was removed and independently proved revoked.

Committed-content preflight passed ESLint, standalone TypeScript, 191 Vitest files with 3,969 tests,
production build with 30 static pages and all routes, zero-vulnerability audit, clean Supabase reset,
85 pgTAP files with 6,918 assertions, all 18 concurrency harnesses, Chromium 23/23 in 7.7 minutes,
fixture cleanup, and `git diff --check`. Focused hosted-adapter coverage passed 5 tests; focused Auth
coverage passed 6 tests; the combined focused release set passed 20 tests.

## Operating Conditions

1. Limit access to the selected Client, named operators, and incident owner through the verified
   private-preview boundary.
2. Monitor the coarse health endpoint and provider logs during every pilot session; HTTP 503 stops
   new work.
3. Treat the preview database as disposable. Do not make it the sole copy of Client records or
   intake data, and use Organization-scoped cleanup only.
4. Keep notifications in-app only and manually communicate invitations or incident updates without
   claiming email or SMS delivery.
5. Use only separately authorized signed intake sources. Sites Studio remains outside this release.
6. Stop and use the rehearsed prior-commit Preview rollback for access, readiness, migration, or
   command-integrity regressions.
7. Do not promote this evidence to production. Production hosting, retention, recovery, monitoring,
   access, communications, and operational approval remain separate gates.
