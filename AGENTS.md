<!-- BEGIN:nextjs-agent-rules -->

# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

## Atlas Engineering Agent Contract

Read these short guides before substantial work:

- [Product vision](docs/atlas/PRODUCT_VISION.md)
- [Engineering standard](docs/atlas/ENGINEERING_STANDARD.md)
- [Security invariants](docs/atlas/SECURITY_INVARIANTS.md)
- [Active milestone](docs/atlas/ACTIVE_MILESTONE.md)
- [Roadmap](docs/atlas/ROADMAP.md)
- [Decision log](docs/atlas/DECISIONS.md)
- [Handoff state](docs/atlas/HANDOFF.md)

The detailed business sources remain [Founder Decisions](docs/FOUNDER_DECISIONS.md),
[Domain Model](docs/DOMAIN_MODEL.md), [Business Rules](docs/BUSINESS_RULES.md),
[Financial Rules](docs/FINANCIAL_RULES.md), [Role Permissions](docs/ROLE_PERMISSIONS.md),
and [Workflows](docs/WORKFLOWS.md). Do not restate or silently override them.

### Non-negotiables

- Resolve tenant authority from the authenticated user's active selected Organization. Never trust browser-supplied actor, role, or Organization authority.
- Keep financial details role-projected and fail closed. Never expose raw UUIDs, SQL/internal errors, Storage locators, hashes, operation IDs, or hidden cross-tenant facts.
- Prefer authoritative PostgreSQL constraints, read models, and transactional RPCs over duplicated browser/server state or workflow logic.
- Preserve unrelated dirty files. Use scoped staging, isolated worktrees, and explicit file ownership; never reset or absorb another contributor's work.
- Complete an approved milestone through audit, implementation, review, integration, repair, validation, and a local commit. Ordinary engineering failures are problems to solve, not reasons to stop.
- Stop only for the conditions in [Engineering Standard](docs/atlas/ENGINEERING_STANDARD.md#stop-conditions). Never deploy, modify production, buy services, expose secrets, or push unless explicitly authorized.
