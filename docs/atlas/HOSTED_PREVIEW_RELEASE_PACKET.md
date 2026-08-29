# Controlled Pilot Hosted-Preview Release Packet

## Recommendation

**NO-GO UNTIL SPECIFIC BLOCKERS ARE RESOLVED**

Repository-side release preparation is complete, but no hosted-preview provider, Supabase project,
credentials, private domain/TLS, Auth allow-list, monitoring target, reset/backup policy, incident
owner, or deployment authorization is available in this environment. No remote deployment or
fictional hosted pilot was attempted. Local acceptance cannot be promoted to hosted-preview or
production evidence.

## Candidate

- Starting product baseline: `38695f357ed278fd58366369cf4daf96f462b97a`.
- Release branch: `release/controlled-pilot-preview-v1`.
- Deployment candidate: `09a3215552463aa09c3ab44b1095bff9bf1cb464`.
- Release-package commit: `20d69b65761e9f17f5f79776030a72e78fd2aad4`.
- Release schema: `202609120001` / `atlas-controlled-pilot-preview-v1`.
- Environment proven: disposable local development only.
- Deployment revision: not established.
- Migrations applied remotely: none.
- Production configuration: incomplete.

## Evidence

The repository package adds a strict server-side validator, a service-role-only schema contract,
and a coarse no-store health endpoint. It rejects insecure hosted origins, wrong Auth callbacks,
wrong trusted-intake destinations, missing or reused keys, public preview access, unverified TLS,
unsupported monitoring/recovery policies, missing incident ownership, revision mismatch, external
notification claims, production-readiness claims, malformed database evidence, and unavailable
connectivity without exposing values or provider errors.

Committed-content validation passes ESLint, standalone TypeScript, 189 Vitest files with 3,947
tests, production build, zero-vulnerability audit, clean local reset, 85 pgTAP files with 6,918
assertions, all 18 concurrency harnesses, and Chromium 23/23 in 5.6 minutes. Focused preview tests
pass 19 application cases and 7 database assertions. Real local runtime probes return the exact
coarse contract as HTTP 200 with live schema access and HTTP 503 with safely unavailable server
credentials. `git diff --check` passes.

The complete local fictional pilot passed provisioning, separate Client Owner acceptance, signed
intake with exact replay and changed-replay conflict, Managed Lead follow-up and conversion, Won
Client linkage, Playbook handoff, Client Request collaboration, recurring delivery, finalized
reporting, in-app notifications, immediate delegated revocation, and immutable history. The full
failure and concurrency matrix passed with safe coarsened outcomes and no duplicate or partial
business evidence. Independent Auth, Organization, notification receipt/event/operation, and
Storage residue is `0|0|0|0|0|0`.

No hosted fictional pilot, hosted rollback, provider privacy control, TLS, Auth console setting,
monitor, backup/reset policy, or remote migration was testable. Operators must configure and verify
those controls, keep Sites Studio private signing material outside Atlas, monitor the private health
route, and use the bounded rollback procedure in `HOSTED_PREVIEW_OPERATIONS.md`. Production remains
explicitly incomplete.

## Conditions To Change Recommendation

1. Authorize a dedicated private application host and nonproduction Supabase project.
2. Configure all redacted environment-contract values and exact Auth redirects through provider
   secret/configuration systems.
3. Select and verify private access, TLS, health monitoring, recovery policy, and incident owner.
4. Apply migrations through `202609120001` and obtain HTTP 200 from the private health endpoint.
5. Provision a fictional Sites Studio source without transferring its private key into Atlas.
6. Pass the complete hosted fictional pilot, failure matrix, immediate revocation, immutable-history,
   and zero-residue checks.
7. Record the exact deployment revision and preserve a tested rollback target.

Only after all seven conditions pass may the recommendation be reconsidered as
`GO WITH EXPLICIT CONDITIONS` for one carefully selected real Client. Production remains a separate
decision and deployment boundary.
