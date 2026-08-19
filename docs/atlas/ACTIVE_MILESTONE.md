# Active Milestone: Command Center Resolution Paths

Status: completed by the milestone commit containing this document.

## Objective

Close the remaining operator-actionability gap by sending supported Command Center
attention to the narrowest safe place where the authoritative action can be completed.
The accepted baseline is `5e538d7 feat: harden operator attention contracts`.

## Delivered contract

- Actionable Payment attention uses the existing opaque `ccn1_` reference to focus the
  authoritative Placement and every currently eligible receipt in the selected
  Organization. Allocation candidates preselect the matching Placement without changing
  any accepted financial command, replay, stale-state, lock, or redaction behavior.
- Owner and Administrator timezone attention links directly to the selected Organization's
  timezone correction section. Finance and other roles retain a safe blocker and cannot
  read or mutate administrative configuration through that route.
- An opaque render-time Organization context binds timezone submissions to the selected
  workspace that rendered the form, so cross-tab Organization switches fail stale.
- PostgreSQL validates timezone names, serializes updates, rejects stale competing writes,
  treats exact retries idempotently, and records one audit event per real change.
- Artwork remains on its accepted opaque focused route. Campaign and Service-obligation
  links were already the narrowest safe destinations supported by current architecture.
- No new upcoming conditions were introduced. The accepted seven-organization-local-day
  publication window remains unchanged rather than expanding this destination milestone.

## Acceptance

PostgreSQL coverage proves multi-receipt focus, clearance-to-allocation continuity,
resolved/stale reference behavior, malformed and forged reference denial, selected-
Organization and multi-membership isolation, role denial, timezone authority, replay,
stale-write rejection, and audit deduplication. Application and browser coverage prove
safe focused URLs, authorized view-model intersection, Payment candidate highlighting,
trusted allocation preselection, timezone form locks, redacted errors, direct settings
access control, and unchanged Artwork and financial mutation behavior.

## Out of scope

No universal routing or settings framework, new financial workflow, notification engine,
printer/package expansion, CRM redesign, onboarding redesign, Sites Studio integration,
or speculative upcoming-work scoring was introduced.
