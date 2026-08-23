# Active Milestone: Managed Client Portfolio Command Center V1

Status: completed by the product commit containing this document.

## Objective

Give an assigned provider operator one provider-context view of authoritative Service attention
across every managed Client they are currently allowed to operate, with safe exact-work entry and
no broad cross-Organization reads.

## Decision

PostgreSQL derives the portfolio only from the authenticated operator's active provider Membership,
active assignment and relationship, delegated Service Delivery scope, archived execution lineage,
client entitlement, underlying effective role, and current Service evidence. Browser rows contain
opaque item keys and safe presentation fields only. Client Requests and external dependencies are
explicitly unsupported rather than inferred from Tasks or notes.

An empty portfolio is healthy only when every authorized relationship and all three implemented
Service queues were evaluated, timezones were confirmed, no read failed, and the bounded result was
not truncated. Item entry revalidates current evidence and atomically selects the exact managed
Client before opening focused work; managed-context actions invalidate the workspace layout so the
selected Organization and navigation cannot remain stale.

## Acceptance

Focused Vitest, TypeScript, ESLint, pgTAP, and Chromium checks cover strict projection parsing,
filters, incomplete and unavailable states, stale/forged references, pending locks, exact replay,
changed replay redaction, satisfy/waive behavior, item-bound context entry, revocation denial,
cross-client isolation, and durable recently completed evidence. Full milestone validation totals
are recorded in `HANDOFF.md`.

## Next

Build Client Requests and Approvals V1 as its own authoritative aggregate, then project REQUESTED
as Waiting on Client and RECEIVED as Human Review Required in Client and provider attention views.
