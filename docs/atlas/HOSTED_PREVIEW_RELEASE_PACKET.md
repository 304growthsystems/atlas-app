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

The accepted local fictional pilot and failure/concurrency suites remain the release-candidate
evidence until they are rerun against an authorized preview. Final local validation totals and the
release-preparation commit are recorded at milestone close.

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
