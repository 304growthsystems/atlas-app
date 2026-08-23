# Active Milestone: Client Requests and Approvals V1

Status: completed by the product commit containing this document.

## Objective

Give managed-service operators and authorized Client Owners or Administrators one authoritative,
traceable Request lifecycle for information, assets, documents, approvals, and confirmations.

## Decision

Client Requests are a distinct private aggregate with REQUESTED, RECEIVED, RESOLVED, and CANCELED
states, immutable events, exact replay, stale-version protection, and optional exact source
lineage. PostgreSQL resolves direct and delegated authority, sensitivity, selected Organization,
Client, responsible owner, Client Contact, provider relationship, assignment, scope, execution
lineage, and current version. Browser references are actor-bound opaque keys.

REQUESTED projects as Waiting on Client and RECEIVED as Human Review Required in Client Command
Center and the Managed Client Portfolio. Portfolio health now requires complete Service and Request
queue evaluation. The recorded channel describes external communication but does not claim Atlas
sent it. Restricted content is redacted outside accepted creator, owner, supervisory, Client
response, and provider lineage.

Attachments are deferred because the accepted private Artwork upload contract is not a safe generic
Request file system. Linked Tasks are also deferred and rejected in V1 because delegated Task
authority and exact cross-domain lifecycle correlation are not yet proven. Request text rejects
credential-like, card-like, and Unicode format-control content.

## Acceptance

Focused and full Vitest, TypeScript, ESLint, production build, clean reset, pgTAP, dedicated Request
concurrency, and secure Chromium coverage prove lifecycle transitions, outcome constraints,
standard and restricted projection, exact and changed replay, stale state, source-lineage dedup,
concurrent winners, revocation, forged references, no raw identifiers, pending locks, complete
attention semantics, immutable history, and fixture cleanup. Exact totals are recorded in
`HANDOFF.md`.

## Next

Build Service Delivery Playbooks V1 with immutable versions, constrained obligation and Request
templates, explicit assignee selection, and snapshot lineage over the existing engines.
