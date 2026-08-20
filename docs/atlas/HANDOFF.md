# Atlas Handoff

Keep this file current at milestone boundaries. It is a concise resume point, not a
transcript or duplicate changelog.

## Current state

- Branch: `feature/client-operations`
- Accepted predecessor: `b55d8e4 feat: add renewal candidate workflow`
- Renewal milestone: `b55d8e4 feat: add renewal candidate workflow`.
- Service milestone: `053a178 feat: complete client service operations acceptance`.
- Current milestone: [Full Browser Baseline Restoration](ACTIVE_MILESTONE.md), completed by the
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

Repeat-sale follow-through was audited and parked on a genuine product choice. Reserving a new
Campaign slot currently creates a new Opportunity, but one Advertiser may have several active
renewal Opportunities from different completed Campaigns. Repository policy does not establish
whether reservation should select one explicitly, choose one automatically, or close/merge
several. Do not guess or silently orphan renewal lineage; resolve that selection policy before
changing `reserve_campaign_slot`.

Client Service Operations now has real Chromium acceptance from recurring materialization through
Command Center completion evidence while the next due Occurrence remains visible. The milestone
also repairs the exact null active-handoff tuple in the hardened Service attention projection;
without that fix, a valid Occurrence with no Task handoff failed the whole Dashboard closed.

Management-scale status was audited and does not support a generic six-state taxonomy yet.
Human-required, blocked, and bounded upcoming evidence already exist; waiting-on-client and
automatically-handled claims lack authoritative responsibility/execution evidence. Do not infer
them. The next safe pilot-readiness priority is explicit Organization timezone confirmation:
onboarding currently applies a valid `America/New_York` default without asking the Owner, so an
incorrect local calendar can look healthy. Preserve compatibility with the protected dirty
general concurrency harness when designing that migration.

The full browser baseline is restored through the owned `npm run test:acceptance` launcher. The
prior Artwork popup failure was missing transient `SUPABASE_SERVICE_ROLE_KEY` injection into an
externally launched Next process, not an application or Storage-security regression. The key is
now obtained from local Supabase status, restricted to bootstrap/server environments, never given
to Playwright, and never printed or persisted. All ten Chromium tests pass through Paid Sale,
Artwork, Production, Closeout, Renewal, and Client Service operations.

The next milestone is Organization Onboarding Integrity V1: require explicit PostgreSQL-validated
IANA timezone selection or confirmation, preserve legacy Organizations without destructive
rewrites, expose actionable unconfirmed configuration safely, preserve selected-Organization and
stale-tab authority, and add real first-run Chromium acceptance.
