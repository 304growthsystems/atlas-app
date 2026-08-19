# Active Milestone: Production Closeout V1

Status: completed by the milestone commit containing this document.

## Objective

Complete the accepted production lifecycle with explicit real-world mailing or publication
evidence and an authoritative final closeout command. Preserve all immutable release,
package, and printer-submission evidence; do not infer fulfillment from planned dates or
introduce a parallel lifecycle state.

## Delivered contract

- `Sent to Printer -> Mailed or Published` is reserved for a dedicated replay-safe RPC that
  records immutable fulfillment kind, actual occurrence time, optional actual quantity,
  confirmation source, evidence reference, variance note, actor, and exact printer lineage.
- `Mailed or Published -> Completed` is reserved for a second replay-safe RPC that atomically
  completes fulfilled Confirmed Placements and the Campaign while preserving open invoices.
- Both commands derive authority from the authenticated user's active selected Organization,
  permit only Owners and Administrators, serialize with cancellation, and fail closed when
  the submitted package is stale or its evidence lineage is inconsistent.
- The role-safe closeout projection omits evidence IDs, operation IDs, hashes, and Storage
  locators. Designer and Finance readers may inspect safe immutable evidence but cannot act.
- The Campaign page presents closeout state and evidence at `#production-closeout`, removes
  the two generic status actions, preserves cancellation before terminal completion, and
  routes stale submitted packages to investigation rather than silent replacement.
- Planned publication dates remain Organization-timezone-relative attention deadlines, not
  proof. Fulfillment removes mailing attention; an immediate completion attention then
  resolves to the same focused closeout destination and disappears after completion.
- Exact replay returns historical success without duplicate evidence, audit, Placement, or
  Campaign effects. Changed operation reuse conflicts safely.

## Acceptance

PostgreSQL coverage proves selected-Organization and role authority, normalization,
immutable evidence, exact and changed replay, stale-package denial, protected generic edges,
atomic Placement completion, safe projection, and completion-attention resolution.
Application coverage proves code-point validation, retry identity, synchronous submit locks,
strict DTO validation, safe error redaction, focused destinations, stale blockers, and the
browser journey from printer handoff through completion.

## Out of scope

No printer, carrier, USPS, or publication API integration; package rebuilding/versioning;
attachment storage; renewal automation; broader Task closeout policy; or reporting redesign
was introduced.
