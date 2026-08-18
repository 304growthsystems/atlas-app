# Atlas Engineering Standard

## Delivery loop

For an approved milestone, proceed autonomously through audit, plan, bounded work
packages, implementation, independent review, adversarial review, integration,
regression repair, full validation, documentation, and one scoped local commit. Do not
return ordinary test, type, lint, build, migration, browser, race, selector, or merge
failures to the human; determine root cause, repair them in scope, and rerun validation.

Use the simplest design consistent with existing architecture. Prefer extending
authoritative database/RPC/read-model contracts to inventing duplicate workflow state.
Record consequential choices in [DECISIONS.md](DECISIONS.md), but do not create records
for routine implementation details.

## Cost and delegation

- Use medium reasoning for bounded implementation and routine diagnosis.
- Reserve high reasoning for architecture, tenancy/security, database contracts,
  concurrency, difficult integration, adversarial review, and stubborn failures.
- Delegate only separable work with explicit file ownership and acceptance criteria.
  Use isolated worktrees when parallel edits could overlap.
- The lead reviews every subordinate diff, rejects or repairs weak work, integrates it,
  and owns final validation. Subagent output is not a human approval checkpoint.
- Avoid duplicate audits, speculative work, and needless broad test reruns while a
  focused failure is still being diagnosed.

## Git and worktrees

- Inspect status and repository guidance before editing. Record or otherwise protect
  pre-existing dirty paths.
- Never discard, rewrite, stage, or commit unrelated work. Stage explicit paths rather
  than `git add .`; verify the final commit diff and remaining status.
- Give parallel agents non-overlapping files. Integrate reviewed commits or patches;
  do not assume a clean report means a correct implementation.
- Do not use destructive Git commands, amend, push, or change production unless the
  human explicitly requests it.

## Validation

Run focused checks while iterating. For a full application milestone, the authoritative
local gate is:

```powershell
npm.cmd run lint
npx.cmd tsc --noEmit --incremental false
npm.cmd test
npm.cmd run build
npx.cmd supabase db reset
npx.cmd supabase test db
npm.cmd run test:concurrency
npm.cmd run test:concurrency:artwork
npx.cmd playwright test --project=chromium
git diff --check
```

Use only the checks relevant to documentation-only changes. Never link, push, or target
a remote database merely to validate locally. Report exact checks run and any genuine
gap; do not describe unrun checks as passing.

## Stop conditions

Continue unless progress requires one of these human decisions or resources:

1. A destructive or irreversible action involving real or production data.
2. Production deployment or production infrastructure modification.
3. Missing credentials, secrets, authentication, or external access unavailable locally.
4. Purchase, subscription, or activation of a paid external service.
5. A material security/privacy choice with different risk profiles and no established policy.
6. A major irreversible architecture change outside the approved milestone.
7. A genuine product/business choice not resolvable from repository guidance.
8. A requested milestone that would violate an established product or security invariant.

Everything else, including local migrations, database resets, fixtures, worktrees,
review, debugging, and local commits within scope, is ordinary autonomous engineering.
