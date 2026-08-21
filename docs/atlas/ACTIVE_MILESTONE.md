# Active Milestone: Clean Checkout Acceptance Determinism

Status: completed by the milestone commit containing this document.

## Objective

Prove the platform-expansion baseline from committed content only and make browser acceptance
deterministic for clean, focused, successful, failed, and interrupted runs.

## Clean authority

The proof runs from an isolated worktree rooted at `40b075e`, without the protected Community
Connect migration, test, or concurrency-harness changes. The checkout uses only committed content,
gitignored public local runtime configuration, and transient local service-role injection. No
credential is passed to Playwright, printed, persisted, or committed.

The acceptance launcher now removes only its fixed `owner@example.com` identity and generated
`onboarding-*@atlas-local.test` identities. It derives their local Organizations, deletes those
Organizations' public rows and Organization-prefixed Artwork Storage objects, delegates Auth graph
deletion to the Supabase Admin API, and verifies residue. Cleanup runs before provisioning and in
`finally`, including focused, failed, and interrupted execution. Cold first-route compilation has
a bounded 30-second smoke assertion rather than the default 5-second assumption.

## Entitlement architecture

Client Operations is an optional general customer-eligible Atlas module whose availability remains
platform-provisioned Organization authority. It is not private 304-only intellectual property and
does not hide Atlas Core identity. Direct Mail requires a separate private Organization entitlement;
role and assignment authority remain independent inside an entitled Organization.

## Acceptance

The exact `40b075e` clean checkout passed ESLint, TypeScript, production build, 59 committed pgTAP
files with 5,674 assertions, all five committed concurrency gates, and `git diff --check`. The
initial Chromium run exposed one cold-compilation timeout after 13 other journeys passed. The repair
passes 108 Vitest files with 3,152 tests and all 14 Chromium journeys. It leaves zero launcher
identities and Organizations, and all 5,674 pgTAP assertions pass afterward without a reset.

## Next

Implement the private Direct Mail Organization entitlement as a separate database and application
boundary. Preserve existing Direct Mail data through evidence-based compatibility, deny all
non-entitled navigation/routes/RPCs, and prove selected-Organization switching and unauthorized-role
behavior without changing the general Client Operations module.
