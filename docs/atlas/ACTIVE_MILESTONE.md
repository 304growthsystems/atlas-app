# Active Milestone: Initial Client Access Invitations V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Give the initial Client Owner, and optionally one initial Administrator, their own Atlas access
without shared credentials, direct database editing, broad Membership administration, or any
ability to choose Organization, role, provider, scopes, modules, or Direct Mail authority.

## Capability

An explicitly authorized managed-Client provisioner can issue a seven-day one-time invitation for
the prepared Owner identity or a fixed Administrator identity. PostgreSQL generates the opaque
secret, stores only its SHA-256 checksum, returns its manual-delivery path once, and keeps private
immutable issuance, revocation, acceptance, and exact-operation evidence. Atlas states that no
email was sent and never reprojects the link after initial issuance.

An authenticated invitee receives only the safe Organization name and fixed role after exact
normalized-email matching. One atomic acceptance revalidates invitation state, expiration,
Organization state, role, identity, expected version, and Membership/Profile conflicts; it then
creates one active Membership, selects the Organization, records acceptance, and enters Client
Home. Exact operation replay returns the established safe result, while changed or reused attempts
fail closed.

## Acceptance

Focused application coverage proves exact response parsing, server-bound candidate selection,
Owner and Administrator issuance, one-time link rendering, replay without token redisplay, safe
login continuation, pending locks, safe unavailable presentation, Client Home entry, and error
redaction. Seventy pgTAP assertions prove least privilege, ordinary Owner denial, hash-only secret
storage, immutable evidence, fixed role and Organization, wrong email, changed replay, used token,
expiry, revocation, inactive Organization, existing Membership conflict, and no partial residue. A
two-session harness proves one acceptance winner and one exact replay with one Profile/Membership
and zero fixture residue.

## Validation

Validation passed ESLint, standalone TypeScript, all 178 Vitest files with 3,872 tests, production
build, zero-vulnerability audit, a clean local Supabase reset, all 82 pgTAP files with 6,791
assertions, all 15 committed concurrency commands, and complete Chromium 23/23 in 6.1 minutes.
Focused invitation coverage includes 20 new Vitest tests and 70 pgTAP assertions. The final
fixture-scoped Auth, Organization, and Artwork Storage residue query was `0|0|0`; `git diff --check`
also passed.

## Remaining Risks

V1 intentionally has no automated email delivery, broad Membership administration, ownership
transfer, hosted deployment, or production notification claim. Secure manual delivery is a human
responsibility. Platform capability grants remain private administrative configuration. Trusted
website source provisioning and environment-specific pilot readiness remain incomplete.

## Next

Implement Trusted Website Source Provisioning V1 without storing a Sites Studio private signing
key or allowing ordinary Client/provider authority to create, rotate, or retarget trusted sources.
