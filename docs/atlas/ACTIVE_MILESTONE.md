# Active Milestone: Client Service Reporting V1

Status: completed by the product commit containing this document.

## Objective

Give authorized 304 operators a trustworthy Client-local Service report workflow and give Client
Owners or Administrators finalized, immutable reports without exposing provider-private operations.

## Decision

Reporting is a PostgreSQL-owned bounded projection and immutable snapshot aggregate. A delegated
operator needs a current relationship and assignment, Client Operations entitlement, and all of
`reporting`, `client_core`, `service_delivery`, and `client_requests`. Direct Client actors can read
finalized snapshots only and cannot preview or finalize.

The operator selects one Client Service and a Client-local window of at most 366 days, reviews
derived Service occurrence and standard Playbook-linked Request evidence, and supplies a normalized
summary and priorities. Restricted Requests are omitted. Finalization re-derives and locks the
authoritative source, refuses incomplete or truncated evaluation, and stores one immutable snapshot.
Corrections append a superseding revision. Exact replay, changed-replay conflict, stale revision,
and concurrent one-winner behavior remain database-owned.

## Acceptance

The database contract passed a clean Supabase reset, 46 focused pgTAP assertions, and a dedicated
concurrency harness covering one winner, stale loser, exact replay, changed replay, loser residue,
and cleanup. The application adds strict opaque DTO parsing, safe action redaction, pending and
same-tick locks, provider preview/finalize controls, finalized-only Client presentation, mobile-safe
cards, and print-safe finalized reports. Focused Vitest, TypeScript, ESLint, and `git diff --check`
complete the committed checkpoint.

## Next

Build Simple Client Home V1 as a direct Owner/Admin-only Organization projection over complete,
plain-language Request, managed work, recent completion, and latest finalized-report evidence.
