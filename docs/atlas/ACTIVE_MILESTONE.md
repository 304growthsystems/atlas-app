# Active Milestone: Renewal Candidate V1

Status: completed by the milestone commit containing this document.

## Objective

Turn authoritative completed Campaign history into role-safe renewal follow-up without
automatically creating a sale, reopening production, copying financial state, or storing a
second candidate lifecycle. Give authorized operators one deliberate, replay-safe action that
creates a new Opportunity with immutable source lineage.

## Delivered contract

- Renewal candidates are derived from completed Campaign and Placement history for active
  Advertisers. An active renewal Opportunity suppresses the candidate and its Command Center
  attention; no candidate row or status is persisted.
- Owner, Administrator, and Sales Manager readers receive the Organization queue. An assigned
  Salesperson receives only their personal queue. Designer and Finance receive no renewal sales
  rows, with PostgreSQL and strict application DTO checks both enforcing that boundary.
- Command Center adds one immediate sales attention contract with existing opaque correlation,
  Task handoff, sensitivity, deduplication, and healthy-window semantics. Its `ccn1_` locator
  focuses `/pipeline` but grants no authority.
- The Pipeline presents completed-history context and active renewal Opportunities without raw
  identifiers or financial amounts. Outstanding receivables are a coarse warning and remain
  independently collectible in Payments.
- A human-selected follow-up date and browser-held operation UUID drive one dedicated
  transaction. The new Opportunity starts at `renewal_due`, carries only the prior active sales
  owner, and deliberately leaves `campaign_id` and `estimated_value_cents` null.
- Source Campaign and Placement lineage is immutable. Exact operation replay returns historical
  success; changed reuse conflicts; concurrent operations permit only one active renewal.

## Acceptance

PostgreSQL coverage proves selected-Organization authority, role projection, opaque keys,
candidate derivation/suppression, immutable lineage, no copied production or financial state,
replay, stale/forged denial, audit cardinality, and safe Command Center resolution. A dedicated
two-session harness proves competing-operation serialization and cleanup. Application coverage
proves exact DTOs, redaction, route focus, retry identity, date-change identity rotation,
pending/double-submit locks, terminal success, and healthy empty semantics. Focused Chromium
acceptance proves Dashboard-to-Pipeline creation and persisted invariants against local
PostgreSQL.

## Out of scope

No automatic renewal, generic Opportunity editor, repeat-sale scoring, CRM integration,
collections mutation, historical Campaign reopening, estimate copying, or production/artwork
copying was introduced. The broader paid-Artwork browser journey remains blocked in its
pre-existing secure asset popup because local asset access returns a redacted failure before
the production/renewal steps; Renewal V1 has independent passing browser acceptance.
