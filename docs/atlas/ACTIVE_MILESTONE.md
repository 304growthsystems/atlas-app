# Active Milestone: Complete Chromium Acceptance

Status: completed by the product commit containing this document.

## Objective

Remove the environment-based skip from the supported first-Organization onboarding journey while
preserving the real Auth, PostgreSQL, timezone, dashboard, and settings behavior.

## Decision

The skipped journey is Category C: its product behavior remains authoritative, but direct
Playwright execution previously converted missing launcher-owned fixture variables into a skip.
The owned `test:acceptance` launcher remains the sole source of a fresh Auth-only identity and
performs targeted pre-run and post-run cleanup. The journey now requires that deterministic fixture
contract instead of conditionally disappearing from the matrix. No service-role secret enters the
browser process and no assertion is weakened.

## Acceptance

The focused runner tests prove credential isolation, Auth-only provisioning, targeted cleanup, and
safe failure redaction. The complete launcher-owned Chromium matrix passes with every current
journey executed and zero conditional skips. TypeScript, ESLint, and diff checks remain green.

## Next

Integrate authoritative Opportunity attention into Managed Portfolio, Client Dashboard, Client 360,
and a focused actor-bound Opportunity workspace. Portfolio health must include the Opportunity queue
and must fail closed on truncation, timezone invalidity, or any queue failure.
