# Active Milestone: Managed Lead Conversion V1

Status: completed by the product commit containing this document.

## Objective

Convert a Qualified managed Lead exactly once into the accepted General Sales Opportunity aggregate
without losing Lead history, duplicating sales attention, or creating Direct Mail or delivery state.

## Decision

Conversion is an explicit managed Sales command. It atomically transitions the Lead to the new
terminal `converted` state, clears its follow-up date, creates one New prospect-linked General
Opportunity with exact source-Lead lineage, and appends immutable conversion plus Opportunity
evidence. Existing contact-attempt history remains unchanged; manual `closed_won` and `closed_lost`
Lead behavior remains available and distinct from conversion.

The command requires current selected managed Client context, active provider and relationship
lineage, an individual active Sales-scoped assignment, a Qualified Lead, an eligible Opportunity
owner, a required next action and UTC due timestamp, and any Active same-Organization Service
interests. Exact replay follows current record authority and precedes stale-version evaluation.

## Acceptance

A clean reset applies the conversion migration. Focused validation passes 52 pgTAP assertions and
90 application tests. The dedicated concurrency harness proves exact replay, changed replay,
competing conversion serialization with zero loser residue, post-revocation replay denial, Direct
Mail and operational Service isolation, and fixture cleanup. Chromium passes the full managed
journey from Lead creation through qualification, conversion, correlated Opportunity visibility,
attention clearing, revocation, and zero residue. TypeScript, scoped ESLint, and `git diff --check`
also pass.

## Next

Integrate authoritative Opportunity attention into Managed Portfolio, Client Dashboard, Client 360,
and a focused actor-bound Opportunity workspace. Portfolio health must include the Opportunity queue
and must fail closed on truncation, timezone invalidity, or any queue failure.
