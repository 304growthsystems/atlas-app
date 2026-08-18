# Atlas Handoff

Keep this file current at milestone boundaries. It is a concise resume point, not a
transcript or duplicate changelog.

## Current state

- Branch: `feature/client-operations`
- Artwork baseline: `160648d feat: complete operational artwork workflow`
- Current milestone: [Operator Command Center V1](ACTIVE_MILESTONE.md), completed by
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

The Command Center accurately presents accepted read-model signals, but the read models
do not yet prove a globally deduplicated queue or that positive summary evidence means
no other attention exists. The recommended next milestone in [ROADMAP.md](ROADMAP.md)
also owns timezone-blindness projection, immediate/upcoming deadline signals, focused
destinations, and authoritative Task sensitivity classification. Do not patch these with
browser role guesses or free-text regexes.
