# Active Milestone: Controlled Pilot Hosted-Preview Release V1

Status: completed by the documentation commit containing this record.

## Objective

Deploy the accepted Controlled Pilot V1 to an exact private nonproduction preview, prove the full
fictional pilot and bounded rollback against the linked preview database, remove transient access
material, and make a truthful recommendation for one carefully selected real Client.

## Result

Application candidate `b7f34a141bf166774c5d7debc9812b1bb900ec06` is deployed at the exact
private Vercel Preview URL recorded in `HOSTED_PREVIEW_RELEASE_PACKET.md`. The stable pilot alias is
bound to that deployment, Vercel Require Log In remains enabled, the dedicated Supabase preview
project is exact through migration `202609120001`, and the coarse health contract returns ready with
`productionReady=false`. Anonymous root access reaches Atlas login only through the provider access
boundary; missing Atlas sessions redirect safely to `/login`, while other Auth failures remain
fail-closed and redacted.

The complete fictional hosted journey passed through provisioning, independent Client acceptance,
trusted intake, Sales, Won linkage, onboarding, delivery, collaboration, reporting, notifications,
and immediate delegated-access revocation. Exact replay is idempotent, changed replay conflicts,
stale and concurrent attempts do not produce partial or duplicate evidence, and immutable history
remains authoritative. Independent post-run audit proved zero database, Auth, and Storage fixture
residue.

Rollback rehearsal created a separate protected Preview from exact prior commit
`a522c33af011fbef4a9b5047025aa3dee6afb968`; it did not move the stable alias or alter migrations.
Temporary acceptance and rollback bypass secrets were removed and proved unable to reach the
application after revocation. No secret value is committed.

## Validation

Committed-content preflight passes ESLint, standalone TypeScript, 191 Vitest files with 3,969 tests,
production build with 30 static pages and all routes, zero-vulnerability audit, clean local Supabase
reset, 85 pgTAP files with 6,918 assertions, all 18 concurrency harnesses, complete local Chromium
23/23 in 7.7 minutes, cleanup, and `git diff --check`. The protected hosted Chromium journey passes
1/1 in 6.4 minutes and its independent remote residue audit returns `0|0|0|0|0|0`.

## Recommendation

`GO WITH EXPLICIT CONDITIONS` for one carefully selected real Client in this private preview. Limit
access to named participants, actively monitor health and safe provider logs, preserve source records
outside the disposable preview database, explain in-app-only delivery, and keep the incident owner
ready to stop activity and execute the rehearsed rollback. Do not claim production readiness or live
Sites Studio intake.

## Remaining Risks

Private access depends on approved Vercel account access rather than a Client-facing preview gateway.
Monitoring and incident response are manually operated. Recovery is disposable reset rather than a
production retention/restore program. Notifications do not leave Atlas. The accepted Supabase client
still uses provider-supported legacy JWT-shaped public and service-role credentials, with the latter
restricted to server-side Vercel Preview configuration. These constraints are acceptable only for
the single controlled preview and must be replaced or explicitly re-approved before production.

## Next

Run one observed Client pilot under the release-packet conditions, capture operator and Client
feedback without storing secrets or real personal information in tickets, and prioritize a
production-readiness milestone covering Client-friendly private access, durable recovery and
retention, external monitoring, notification delivery decisions, and current Supabase key support.
