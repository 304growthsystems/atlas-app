# Active Milestone: Selected-Organization Context V1

Status: completed by the milestone commit containing this document.

## Objective

Make the active Atlas workspace continuously understandable and make the accepted secure
Organization chooser discoverable during ordinary operation. This reduces wrong-context pilot
risk without changing tenant authority or exposing Membership records.

## Authority contract

The shell displays only the selected Organization presentation name already returned by the
caller-only current Membership context. The fixed `/organizations/select` destination grants no
authority. The chooser continues to return only internal-role choices with user-bound opaque
`org1_` keys, and PostgreSQL revalidates current Profile, Membership, Organization, and selection
state under the accepted serialized contract.

No Organization, Membership, Profile, user, operation, or database identifier is added to shell
markup. External roles remain outside the workspace shell. Invalid or stale selected context keeps
the existing fail-closed recovery path to the secure chooser.

## Operator experience

Every workspace page names the currently selected Organization in the application shell and offers
one consistent `Switch organization` action. After a successful switch, the shell immediately
reflects the newly authoritative selection. Single-Organization operators may still inspect their
only valid choice; Atlas does not invent a separate availability flag or duplicate Membership state.

## Acceptance

Focused component and selected-context coverage proves the role-safe name, fixed destination,
Unicode format-control rejection, normalization, neutral fallback, and absence of browser authority
fields. The existing real multi-Organization Chromium journey now
enters the chooser from the Dashboard, verifies only opaque option values, switches in both
directions, observes the shell context update, rejects UUID leakage in chooser and workspace markup,
and removes its Organization and Membership fixtures.

Milestone validation passed 29 focused component/projection tests, 103 Vitest files with 3,120
tests, ESLint, TypeScript, production build, `git diff --check`, the focused switch journey, and all
14 accepted Chromium journeys.

## Audit outcome and next

The post-readiness audit found no unsupported first-Campaign or generic environment-health feature
to add: Campaign creation already has a direct role-gated path and paid-sale acceptance, while the
local launcher already checks loopback configuration, Auth health, and the application port.

The next independent safe blocker is acceptance fixture lifecycle ownership. The launcher currently
creates a random first-run Auth identity before its child-process cleanup scope, and the onboarding
journey may create its Organization without launcher-owned teardown. A future milestone should add
idempotent success/failure/interruption cleanup and explicit zero-residue proof without weakening
the transient secret boundary.
