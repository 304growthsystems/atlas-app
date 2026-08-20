# Atlas Handoff

Keep this file current at milestone boundaries. It is a concise resume point, not a
transcript or duplicate changelog.

## Current state

- Branch: `feature/client-operations`
- Accepted predecessor: `af87b62 fix: restore full Atlas browser acceptance`
- Renewal milestone: `b55d8e4 feat: add renewal candidate workflow`.
- Service milestone: `053a178 feat: complete client service operations acceptance`.
- Browser baseline: `af87b62 fix: restore full Atlas browser acceptance`.
- Current milestone: [Organization Onboarding Integrity V1](ACTIVE_MILESTONE.md), completed by the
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

Repeat-sale reservation policy is now established: one reservation may link to exactly one
eligible active Opportunity. Exactly one eligible Opportunity may be preselected; several require
explicit operator selection. PostgreSQL must revalidate the selected Opportunity and leave every
unselected Opportunity unchanged. Never merge or silently close Opportunities, and never copy
prior financial, Artwork, production, fulfillment, closeout, audit, or operation evidence.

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
to Playwright, and never printed or persisted. All ten Chromium tests pass through Paid Sale,
Artwork, Production, Closeout, Renewal, and Client Service operations.

The next milestone is Renewal Reservation Linkage V1. Extend the existing reservation architecture
so one eligible active Opportunity can be preselected, several require explicit selection, and the
chosen lineage is revalidated transactionally without changing unselected Opportunities or copying
prior lifecycle evidence.
