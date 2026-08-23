# Active Milestone: Dependency Security Remediation

Status: completed by the maintenance commit containing this document.

## Objective

Remove the six high-severity npm audit findings reported at the Managed Service Control Plane
baseline without a forced or semver-major dependency rewrite.

## Decision

Atlas aligns `next` and `eslint-config-next` at `16.3.2`. The compatible framework update brings
patched Next.js, PostCSS, and Sharp lines; the lockfile also selects patched Nano ID, JS-YAML, and
Brace Expansion versions. Atlas does not add overrides, force incompatible upgrades, or claim that
tooling-only code paths are application runtime surfaces.

## Acceptance

The resulting dependency tree reports zero npm audit findings. ESLint, TypeScript, all 115 Vitest
files with 3,253 tests, production build, a clean Supabase reset, all 61 pgTAP files with 5,817
assertions, all six established concurrency suites, all 17 accepted Chromium journeys, fixture
cleanup, and diff checks pass.

## Next

Build the provider- and operator-scoped Managed Client Portfolio Command Center over only active
relationships, active assignments, implemented scopes, authoritative Service evidence, and
explicit complete-window semantics.
