# Active Milestone: Role-Projected Service Catalog

Status: completed by the milestone commit containing this document.

## Objective

Give authorized internal operators a practical Service Catalog workspace using the accepted
Service Definition lifecycle, without rebuilding Client Service delivery or exposing private
record identity.

## Authoritative contract

PostgreSQL remains authoritative for selected-Organization context, active actor state, role
projection, lifecycle transitions, replay evidence, and immutable history. Owner and Administrator
may create, edit Draft or Active Services, activate Draft Services, and retire Draft or Active
Services. Sales Manager may create and edit Draft Services only. Finance receives Active and
Retired read-only identity; Salesperson and Designer receive Active read-only identity; external
roles fail closed.

The browser catalog uses the immutable Organization-scoped Service code and rendered `updated_at`
version, never the private Service Definition UUID. Exact operation replay is resolved before stale
version comparison, changed operation reuse conflicts, failed stale commands do not consume the
operation identity, and every first success retains one immutable event and operation snapshot.

## Operator experience

The workspace supports role-safe status scopes, human-readable names and descriptions, Draft
creation and editing, explicit activation, confirmed terminal retirement, and clear Client
assignment context. Only roles permitted to create Client Services receive the assignment path.
Delivery schedules remain configured on Client Services and are not duplicated into the catalog.

## Acceptance

Focused pgTAP proves UUID-free result shapes, role projection, cross-Organization denial, stale
rejection, operation reuse, exact replay after later lifecycle change, direct Draft retirement,
assignment authority, and evidence cardinality. A deterministic two-session harness proves one
update/retire winner with one residue-free stale loser and one first result plus one exact replay
under an advisory-lock barrier. Focused application tests cover strict inputs, safe result parsing,
pending locks, retry identity, stale messaging, safe error redaction, and projected controls. Real
Chromium acceptance creates, edits, activates, and assigns a Service through the existing Client
workflow while proving private Definition identity is absent and fixture cleanup is complete.

## Next

Audit the next independent controlled-pilot blocker, prioritizing first-use readiness and
configuration guidance. Do not broaden parked Membership lifecycle policy or duplicate accepted
Service Operations.
