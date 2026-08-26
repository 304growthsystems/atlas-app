# Active Milestone: Client Home Sales and Onboarding V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Give direct Client Owner and Administrator users a truthful, bounded view of new business and
new-Service onboarding without exposing provider-private CRM, assignment, financial, or operation
details and without weakening the existing Request, delivery, or report destinations.

## Contract

The authoritative Client Home projection now evaluates Sales, onboarding, Requests, delivery, and
reports separately as `complete`, `incomplete`, `non_applicable`, `truncated`, or `unavailable`.
The application validates those exact states and shows an all-clear only when every supported
source is complete or non-applicable and the result is not truncated.

Sales is aggregate-only: Client-local recent Lead, follow-up, open Opportunity, and immutable Won
or Lost event counts. Onboarding derives exact Won Client linkage, explicit sold-Service decisions,
Playbook handoff or existing-Service linkage, and first delivery evidence. Neither source exposes a
destination. Existing actor-bound Request and finalized-report destinations retain their authority,
redaction, and replay behavior.

## Acceptance

Focused application tests passed 31/31 and focused Client Home pgTAP passed 38/38. The managed
service Chromium journey passed independently, the compatibility repair passed both affected
journeys 2/2, and the complete matrix passed 22/22 in 7.3 minutes with successful namespaced
database, Auth, and Storage cleanup.

## Validation

Full validation passed 168 Vitest files with 3,791 tests, ESLint, standalone TypeScript, production
build, `npm audit` with zero vulnerabilities, clean local Supabase reset, all 78 pgTAP files with
6,601 assertions, all 12 concurrency commands, complete Chromium 22/22, and `git diff --check`.

## Remaining Risks

Client Home intentionally reports operational counts rather than revenue, ROI, conversion,
attribution, contact detail, Opportunity identity, or website performance. Development-mode Next.js
destination-stream and transient module-access diagnostics remain nonfatal observations when the
authoritative browser and database assertions pass.

## Next

Implement Trusted Website Lead Intake V1 as a private, signed, versioned, replay-safe Atlas boundary
for a future Sites Studio outbox. Do not add a public unsigned endpoint, production credentials,
fuzzy deduplication, browser-selected Organization authority, or Sites Studio changes.
