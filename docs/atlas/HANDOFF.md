# Atlas Handoff

Keep this file current at milestone boundaries. It is a concise resume point, not a
transcript or duplicate changelog.

## Current state

- Branch: `feature/client-operations`
- Accepted baseline: `5e538d7 feat: harden operator attention contracts`
- Current milestone: [Command Center Resolution Paths](ACTIVE_MILESTONE.md), completed by
  the commit containing this handoff.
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

Correlation intentionally covers only proven workflow/Service Task lineage; arbitrary
manual Tasks remain independent. Focused Artwork and Payment navigation use opaque,
presentation-safe references resolved against current selected-Organization visibility.
Singleton timezone configuration uses a stable selected-Organization route rather than a
record identifier. Organization creation still applies the legacy default timezone without
asking the owner; a future configuration-integrity milestone should make that initial choice
explicit without changing the accepted correction path. The seven-day upcoming production
window remains limited to authoritative Campaign publication dates.
