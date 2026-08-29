# Active Milestone: Controlled Pilot Hosted-Preview Release Preparation V1

Status: completed by the documentation commit containing this record.

## Objective

Turn the accepted local Controlled Pilot V1 into an exact, secret-safe private-preview deployment
package without broadening the product or claiming a hosted or production release.

## Capability

Atlas now evaluates release readiness only on the server. The fixed environment contract proves
canonical application and Supabase origins, distinct configured keys, exact verified Auth callback,
trusted-intake configuration or explicit non-applicability, in-app-only notifications, withheld
production readiness, and service-role database connectivity. Hosted preview additionally requires
private access, verified TLS, supported monitoring and recovery policies, a safe incident-owner
label, and exact equality between the configured release revision and immutable provider deployment
revision.

The public no-store health route exposes only ready or unavailable, the fixed release identifier,
the environment class, in-app-only notification semantics, and `productionReady=false`. Individual
checks, URLs, keys, provider failures, SQLSTATE, tenant facts, and internal identifiers remain
server-only. Missing, malformed, unavailable, or extra database evidence fails closed.

## Database

Migration `202609120001_hosted_preview_release_contract.sql` adds one stable security-definer
function returning fixed schema capability evidence. Execute is granted only to `service_role`;
anonymous and authenticated users have no access. The function returns no tenant, credential,
provider, URL, operation, or production-readiness data and changes no business aggregate.

## Environment Result

No authorized application host, preview Supabase project, deployment credentials, private domain,
TLS configuration, Auth allow-list, monitor, reset/backup policy, incident owner, or deployment
authorization exists in this environment. No remote migration, hosted fictional pilot, hosted
deployment, production deployment, DNS change, or Sites Studio modification was attempted. The
release recommendation is `NO-GO UNTIL SPECIFIC BLOCKERS ARE RESOLVED`.

## Validation

From committed release content, validation passes ESLint, standalone TypeScript, all 189 Vitest
files with 3,947 tests, production build, zero-vulnerability audit, a clean local Supabase reset,
all 85 pgTAP files with 6,918 assertions, all 18 concurrency harnesses, and Chromium 23/23 in 5.6
minutes. Focused preview coverage passes 19 application tests and 7 database assertions. Real local
runtime probes return the exact coarse contract with HTTP 200 for live schema connectivity and HTTP
503 for safely simulated server-credential failure. Independent Auth, Organization, notification
receipt, notification event, notification operation, and Storage residue is `0|0|0|0|0|0`;
`git diff --check` passes.

## Remaining Risks

Hosted environment, access, migration, TLS, Auth, monitoring, recovery, rollback, incident-response,
and complete hosted-pilot behavior remain unproven. Provider privacy controls and deployment-revision
mapping cannot be self-attested by repository code. Local evidence must not be promoted to hosted or
production evidence.

## Next

Authorize a dedicated private nonproduction application host and Supabase project, configure the
redacted contract and exact Auth redirects, apply migrations through `202609120001`, then run the
complete fictional hosted pilot, failure rehearsal, rollback test, and zero-residue verification.
Do not invite a real Client until those gates change the factual no-go recommendation.
