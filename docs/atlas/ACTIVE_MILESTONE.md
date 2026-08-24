# Active Milestone: General Sales Opportunities V1

Status: completed by the product commit containing this document.

## Objective

Give direct Atlas Sales teams and authorized 304 managed operators one general commercial pipeline
from New through Qualified, Proposal, Decision, Won, or Lost without requiring or modifying private
Direct Mail production.

## Decision

The legacy `public.opportunities` aggregate is structurally Direct Mail-specific: it requires an
Advertiser, carries Campaign/Placement lifecycle stages, and becomes Won through paid production
confirmation. General Sales therefore uses one new `general_sales_opportunities` aggregate rather
than widening accepted Direct Mail history or creating a projection that misstates those semantics.

Every active general Opportunity has one currently eligible Sales owner, a canonical next action,
and an authoritative due timestamp. Won and Lost are terminal. Optional estimated value is stored
as bounded integer minor units with the selected Organization currency. Service interests are
validated same-Organization Active Service context only and create no delivery state.

Direct authority requires the active selected Organization and an eligible Sales role. Managed
authority additionally requires the current active provider relationship, individual assignment,
Sales scope on both, archived execution lineage, and effective Sales role. Browser reads and
commands use actor-bound opaque keys, immutable events, exact operation replay, stale versions,
database financial projection, and safe failures.

## Acceptance

A clean Supabase reset applies the migration. Focused validation passes 63 pgTAP assertions and 108
application tests across database authority, Direct Mail-disabled access, owner and Service
selection, stage and terminal rules, replay/stale behavior, strict DTOs, redaction, navigation,
and pending/double-submit locks. A dedicated two-session concurrency harness proves terminal race
serialization, stale-loser cleanup, and exact replay. Chromium proves the full Won/Lost journey in a
Direct Mail-disabled Organization. TypeScript, scoped ESLint, and `git diff --check` also pass.

## Next

Implement explicit one-time conversion from a Qualified managed Lead into this aggregate. Conversion
must be atomic, replay-safe, concurrency-tested, preserve Lead history, transition the Lead to a new
terminal Converted state, and create no Direct Mail record.
