# Atlas Handoff

Keep this file current at milestone boundaries. It is a concise resume point, not a
transcript or duplicate changelog.

## Current state

- Branch: `feature/client-operations`
- Accepted predecessor: `ece2130 feat: link renewal opportunities to reservations`.
- Renewal milestone: `b55d8e4 feat: add renewal candidate workflow`.
- Service milestone: `053a178 feat: complete client service operations acceptance`.
- Browser baseline: `af87b62 fix: restore full Atlas browser acceptance`.
- Onboarding milestone: `f28c516 feat: harden organization onboarding`.
- Renewal linkage milestone: `ece2130 feat: link renewal opportunities to reservations`.
- Membership boundary milestone: `3bd85db feat: harden membership read boundary`.
- Current milestone: [Reservation Concurrency Alignment](ACTIVE_MILESTONE.md), completed by the
  commit containing this handoff.
- Push status: no push is authorized by the active milestone.

## Protected pre-existing work

At this baseline, these unrelated dirty paths must remain unstaged and unmodified unless
a future owner explicitly changes their scope:

- `scripts/concurrency-harness.mjs`
- `supabase/migrations/202608150001_community_connect_adapter_foundation.sql`
- `supabase/tests/community_connect_adapter_foundation_test.sql`

Always re-inspect `git status`; this list does not make other unexpected changes safe to
absorb. Use explicit staging and verify protected work remains outside milestone diffs.

## Resume protocol

1. Read `AGENTS.md`, this handoff, the active milestone, and relevant canonical domain docs.
2. Inspect branch, HEAD, worktrees, status, and recent commits before assigning file ownership.
3. Audit existing authoritative attention data and tests before proposing schema.
4. Continue through review, adversarial testing, full validation, and one scoped local commit.
5. Update this handoff with the accepted commit, remaining risks, protected work, and next milestone.

Do not treat a stale handoff statement as stronger evidence than repository state.

## Remaining contract work

Completed Campaign history now produces a derived, role-scoped renewal signal and one deliberate
path to a new lineage-bound `renewal_due` Opportunity. Candidate state is not persisted, prior
Campaign/Placement history remains terminal, and receivables stay separate.

Repeat-sale reservation is now linked through the existing Campaign path. One eligible Opportunity
is preselected, several require explicit selection, and no eligible Opportunity preserves direct
reservation. PostgreSQL revalidates actor selection, role/assignment, Advertiser, Campaign, slot,
category, and Opportunity state under lock. Browser-facing selected Advertiser and continuation
Campaign context is opaque and resolved authoritatively server-side. Selected operations have
exact replay and an immutable private ledger; one active Placement per renewal Opportunity prevents duplicate evidence without changing general multi-slot sales. Unselected
Opportunities and all prior financial, Artwork, production, fulfillment, closeout, audit, and
operation evidence remain unchanged.

Client Service Operations now has real Chromium acceptance from recurring materialization through
Command Center completion evidence while the next due Occurrence remains visible. The milestone
also repairs the exact null active-handoff tuple in the hardened Service attention projection;
without that fix, a valid Occurrence with no Task handoff failed the whole Dashboard closed.

Management-scale status was audited and does not support a generic six-state taxonomy yet.
Human-required, blocked, and bounded upcoming evidence already exist; waiting-on-client and
automatically-handled claims lack authoritative responsibility/execution evidence. Do not infer
them.

Organization Onboarding Integrity now requires explicit PostgreSQL-validated IANA selection for
new Organizations. Legacy timezone values remain unchanged and unconfirmed unless existing audit
evidence matches; Owners and Administrators can confirm or update them through stale-safe settings.
Unconfirmed configuration emits one role-safe critical Command Center blocker and suppresses
healthy semantics. Auth-only login reaches first-run setup, and real Chromium acceptance covers
invalid selection, successful setup, health, settings discovery, and confirmation.

The full browser baseline is restored through the owned `npm run test:acceptance` launcher. The
prior Artwork popup failure was missing transient `SUPABASE_SERVICE_ROLE_KEY` injection into an
externally launched Next process, not an application or Storage-security regression. The key is
now obtained from local Supabase status, restricted to bootstrap/server environments, never given
to Playwright, and never printed or persisted. The accepted Chromium suite passes through first-run
Onboarding, Paid Sale,
Artwork, Production, Closeout, Renewal, and Client Service operations.

The controlled Pilot Readiness audit found Organization onboarding, atomic first Owner creation,
timezone confirmation, first Client creation, selected-Organization context, and local browser
bootstrap already complete. It found and repaired a higher-severity Membership read boundary:
application roles now have no direct Membership table access, selected context is caller-only,
Organization choices use opaque per-user keys, and Artwork attribution is role/lineage-bound.

Final Membership-boundary validation passed: clean Supabase reset; all 55 pgTAP files with 5,624
assertions; all 98 Vitest files with 3,062 tests; ESLint; TypeScript; production build; the dedicated
two-session Membership/Organization archive race; Artwork and Renewal concurrency; and all 12
secure Chromium journeys. The protected general concurrency harness still rejects the safe
`RESERVATION_CONCURRENT_STATE_CHANGE` loser from its Campaign-transition race because its unchanged
allowlist recognized only `RESERVATION_UNAVAILABLE`. Reservation Concurrency Alignment now maps
either PostgreSQL-selected transition/reservation transaction victim to the authoritative safe
token and accepts it only in the two exact reservation races. Slot reduction remains a one-winner
race. Campaign transition and reservation permit the valid reservation-first serialized outcome in
which both commit; every failing operation must return its exact scenario-safe token. Both
scenarios verify outcome-specific aggregate and evidence state, unchanged unrelated Opportunity
work, zero loser residue, and complete cleanup. The unrelated Community Connect harness hunks and
its migration/test remain separately owned.

The next implementation-ready blocker is the missing Service Catalog UI. PostgreSQL, DAL, and
Server Actions already authorize Owner/Administrator lifecycle and Sales Manager Draft creation,
but no route lets a new operator create and activate the first Service Definition. Membership
invitation/acceptance, role mutation, removal/history, first Administrator continuity, ownership
transfer, and a generic readiness checklist remain parked pending explicit product/security policy.
