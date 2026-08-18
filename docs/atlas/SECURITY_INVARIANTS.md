# Atlas Security Invariants

This is a concise engineering checklist. Detailed authority is defined by
[Role Permissions](../ROLE_PERMISSIONS.md), [Financial Rules](../FINANCIAL_RULES.md),
and [Business Rules](../BUSINESS_RULES.md).

## Tenancy and selected Organization

- Every tenant-owned read, write, relationship, export, file access, audit, and job is
  scoped to one Organization.
- Resolve Organization, actor, active Profile, Membership, and role from trusted session
  context. A supplied Organization or record ID is only an identifier to validate, never
  authorization.
- Enforce the active selected Organization even for users with memberships in multiple
  Organizations. Reject ambiguous, inactive, mismatched, foreign, or stale context.
- Preserve same-Organization lineage in constraints and authoritative commands. RLS,
  grants, RPC checks, and application projections are complementary defenses.

## Authority and data minimization

- PostgreSQL constraints and narrow transactional `SECURITY DEFINER` RPCs are the final
  authority for sensitive transitions, concurrency, replay, and evidence. Application
  validation improves feedback but does not replace database checks.
- Prefer role-safe read models and bounded projections. Do not restore direct table
  access to bypass a read failure or duplicate authoritative state in UI code.
- Financial mutations and calculations use authoritative integer-cents evidence. Expose
  costs, margins, payments, and evidence only to roles permitted by
  [Financial Rules](../FINANCIAL_RULES.md); coarse readiness must not reveal amounts or
  financial evidence identities.
- Private Storage paths, object locators, checksums, secrets, service-role credentials,
  and internal evidence are never presentation data.

## Safe failures and presentation

- Fail closed without confirming whether a foreign record exists.
- Map expected failures to stable, human-readable messages. Log only safely redacted
  diagnostics; never render SQLSTATE, raw database messages/payloads, stack traces, or
  internal error details.
- Never display raw UUIDs or use them as fallback labels. Also keep operation IDs,
  evidence IDs, attention keys, hashes, and Storage locators out of the DOM, URLs,
  downloads, and client-visible errors unless an explicit safe contract says otherwise.
- Preserve exact replay, stale-version checks, lock ordering, and double-submit defenses
  when changing a workflow.

Security-sensitive changes require adversarial tests for foreign Organization IDs,
wrong selected Organization, multi-membership, unauthorized roles, stale state, replay,
concurrency where relevant, and presentation/error redaction.
