# Active Milestone: Sales and Onboarding Evidence in Client Reporting V1

Status: completed by the product commit containing this document.

## Objective

Extend immutable Client Service Reports with bounded, Client-linked Sales and Won-sale onboarding
evidence without implying revenue, ROI, attribution, website performance, or conversion impact that
Atlas cannot prove.

## Decision

PostgreSQL remains authoritative. A report attributes a Lead only through exact
`managed_lead -> source_managed_lead Opportunity -> immutable Won Client linkage` evidence. Sales
Opportunity counts form a Client-linked cohort created in the Client-local report window; the stage
distribution records the current stage of that exact cohort. Onboarding counts use immutable Won
linkage, decision, confirmed Service, handoff, and existing-Service linkage evidence in the same
Client-local window.

Missing delegated Sales scope is non-applicable: every Sales detail is null and finalization may
continue. Missing Service Delivery scope is applicable but incomplete: legacy delivery, Request,
Playbook, and onboarding details are null and finalization is denied. Current-scope finalized reads
also redact unsupported delivery evidence and unstructured operator narrative. Direct Client
Owner/Administrator reads retain the accepted client-visible immutable report.

## Product Result

The reporting workspace now shows safe Lead, Opportunity, stage, onboarding-decision, confirmed
Service, pending handoff, completed handoff, and existing-Service linkage aggregates. It labels
unavailable evidence rather than displaying false zeros, omits raw identifiers and provider-only
lineage, and preserves the original delivery summary and correction history when authority permits.

Snapshots persist the additive evidence under database constraints that enforce exact nullability,
count relationships, and stage-object keys. Finalization re-derives all bounded sources after
locking them, preserves exact replay before stale comparison, and leaves no loser snapshot, event,
or operation evidence.

## Acceptance

The managed-service Chromium journey passed 1/1 through real Lead intake, two contact attempts,
conversion, Won Client linkage, sold-Service decision, Service handoff, report preview/finalization,
missing-Sales projection, missing-Service-Delivery lock, Client Home destination, direct Client
history, cross-tenant denial, relationship revocation, and bounded cleanup.

## Validation

Validation passed 168 Vitest files with 3,786 tests, ESLint, TypeScript, production build, a clean
Supabase reset, all 77 pgTAP files with 6,594 assertions, all 12 committed concurrency commands, and
the managed-service Chromium journey 1/1. `npm audit` reported zero vulnerabilities,
`git diff --check` passed, and the final bounded Auth, Organization, Client, won-sale linkage, and
Storage residue query returned `0|0|0|0|0`.

## Remaining Risks

Sales metrics are operational counts, not marketing attribution or financial outcomes. Opportunity
stage distribution is the current state of the report-window creation cohort, not a historical
stage-as-of reconstruction. Finalized report correction remains the existing superseding-snapshot
workflow; onboarding decisions themselves still have no correction workflow.

## Next

Implement Client Home Sales and Onboarding V1 from the accepted safe report and lineage evidence.
Keep client-facing language factual and do not expose provider assignments, private notes, values,
operation evidence, or unsupported performance claims.
