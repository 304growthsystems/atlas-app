# Active Milestone: Controlled Pilot First-Use Readiness V1

Status: completed by the milestone commit containing this document.

## Objective

Make a minimally configured Organization understandable and actionable for a controlled
304 Growth Systems pilot without introducing a persisted checklist or a second source of
workflow truth.

## Authoritative contract

PostgreSQL derives five factual setup conditions in one selected-Organization snapshot:
a valid explicitly confirmed IANA timezone, an Active Service, an Active Client, an Active
Client Service joined through those Active parents, and an Active Service Obligation joined
through that operational chain. Any supported Obligation schedule is valid; recurrence is not
invented as a universal policy requirement.

Owner and Administrator receive the detailed identifier-free facts. Other internal roles
receive only `operational` or `administrator_required`, with every domain fact redacted.
External roles fail closed. The projection contains no UUID, Membership, name, count, financial,
Task, operation, or destination field. Fixed destinations are selected in application code and
grant no authority.

## Operator experience

The Dashboard presents missing steps in dependency order with the reason, resolving authority,
focused destination, and current blocker. Completed steps disappear. Once all five facts exist,
the checklist collapses to a compact factual foundation statement rather than permanent green
ceremony. This experience remains separate from Command Center attention: an Organization may
truthfully have no current visible attention while still needing first-use setup.

## Acceptance

Focused pgTAP proves the exact authenticated-only contract, lifecycle exclusions, foreign-row
isolation, one-time Obligation validity, multi-membership switching, inactive actor denial,
coarse-role redaction, and external denial. Strict application tests reject malformed, extra, and
internally inconsistent DTO fields and preserve safe error redaction. Real Chromium acceptance
selects a blank fictional Organization through an opaque key, confirms timezone, creates and
activates the complete Service delivery chain, materializes two weekly Occurrences, satisfies one,
preserves the next recurrence, verifies coarse and external role behavior, and removes every
fixture row.

The previously accepted baseline was also reverified from clean committed content. Commit
`3c34b86` repaired lockfile reproducibility and the secure transient local Supabase status fallback;
its clean suite passed 56 pgTAP files with 5,593 assertions, 100 Vitest files with 3,095 tests,
all five concurrency gates, production build, and all 13 then-accepted Chromium journeys.

## Next

Audit the remaining controlled-pilot blockers and choose only the highest-value independent work
supported by existing policy. Keep Membership lifecycle policy parked and do not treat setup
readiness as deployment or production-data readiness.
