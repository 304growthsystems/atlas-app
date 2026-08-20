# Active Milestone: Client Service Operations Acceptance

Status: completed in `053a178 feat: complete client service operations acceptance`.

## Objective

Prove one existing non-postcard Client Service workflow end to end without inventing a new
service framework: an operator can materialize authoritative recurring work, discover it in
Command Center, record completion evidence, and retain the next recurrence as visible work.

## Delivered contract

- A focused real-browser journey covers an active Website Care Client Service with a weekly
  Obligation. The operator deliberately materializes two eligible dates; no browser date or
  future horizon is trusted.
- The overdue Occurrence appears in Command Center with safe Client context and routes to the
  existing Obligation workspace. Satisfaction requires a canonical completion summary and
  records one immutable `manual_completion` evidence row through the existing replay-safe RPC.
- The satisfied Occurrence leaves Open attention and remains visible in terminal history with
  its summary. The current recurring Occurrence remains Open and due today; parent Client
  Service and Obligation lifecycles remain Active.
- A forward migration repairs the Command Center Service projection so a row without an active
  Task handoff returns the exact all-null handoff tuple. Active handoff content keeps the
  existing role-based safe redaction. This prevents one valid unhanded-off Occurrence from
  failing the entire Dashboard DTO closed.

## Acceptance

Focused pgTAP proves the exact no-handoff tuple and retains the established role, timezone,
deduplication, Task-handoff, terminal-state, and cross-tenant coverage. Focused Chromium proves
materialization, Command Center routing, evidence-backed satisfaction, terminal history, next
recurrence visibility, operation/evidence cardinality, and unchanged parent lifecycle against
local PostgreSQL.

## Out of scope

No automatic materialization, Task creation, satisfaction, external-delivery claim, automation
status, generic service configuration, billing, or schedule reinterpretation was introduced.
Definition-level `next_due_on` remains the accepted schedule-only projection; Occurrences remain
authoritative for persisted due and terminal state.
