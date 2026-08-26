# Active Milestone: Won-Sale Onboarding Attention and Client 360 Lineage V1

Status: completed by the product commit containing this document.

## Objective

Surface the accepted post-Won onboarding contract across Managed Client Portfolio, Client
Organization Dashboard, the Opportunity workspace, and Client 360 without duplicating attention,
leaking provider-only delivery facts, or converting incomplete evidence into health.

## Decision

PostgreSQL remains authoritative. Client-context onboarding attention comes from
`get_managed_won_sale_onboarding_portfolio`; provider-root attention comes from
`get_provider_won_sale_onboarding_portfolio` and enters the exact managed Client through
`enter_provider_won_sale_onboarding_portfolio_item`. Client 360 derives exact sales-to-Service
history from `get_client_sales_service_lineage_v2`. Browser code strictly parses these bounded
projections and uses opaque destinations only.

An already-active exact Client Service is reconciled only by an explicit operator decision. Atlas
records immutable Opportunity, onboarding decision, sold Service, and Client Service linkage while
leaving the existing Client Service, Playbook, owner, dates, obligations, Requests, and history
unchanged. Resolution commands preserve exact replay before stale comparison, reject competing
handoff/link races, and leave no loser evidence or partial operational state.

## Product Result

The Dashboard and Managed Portfolio distinguish decision required, sold Services confirmed,
partial handoff, Service Delivery scope required, terminal no-onboarding, and completed outcomes.
Provider-root cards use authoritative context entry; client-context cards use their exact opaque
Opportunity destination. Sales-only operators receive a coarse Service Delivery blocker without
counts. Client 360 shows role-safe Won Opportunity, sales owner, decision, confirmed Service,
onboarding result, linked Client Service, Playbook version, first due date, and obligation state.

Empty results are healthy only for complete evaluated windows. Truncated, unavailable, rejected,
or partially evaluated projections remain incomplete. Missing delegated Sales authority is
explicitly not applicable; an onboarding source outage is unavailable rather than not applicable.
Terminal no-onboarding and completed outcomes clear attention without being treated as missing
work.

## Acceptance

The focused Chromium journey passed 1/1 and the complete Chromium matrix passed 22/22. Together they
prove decision-required attention, guided activation, attention clearing, exact Client 360 lineage,
and first-obligation presentation. Local acceptance
uses a namespaced disposable Owner supplied through `PLAYWRIGHT_LOCAL_OWNER_*` with standalone
developer defaults. Cleanup is bounded to that fictional namespace and explicitly removes and
verifies immutable existing-Service linkage evidence as well as related onboarding events and
operations. It does not modify unrelated local records.

## Validation

All 168 Vitest files with 3,755 tests, ESLint, TypeScript, and `git diff --check` passed. Production
build, dependency audit, local Supabase reset, pgTAP, and concurrency validation had already passed
for this milestone state. The focused Chromium journey passed 1/1, the complete matrix passed 22/22
in 5.5 minutes, and final bounded cleanup exited successfully with zero reserved fixture residue.

## Remaining Risks

V1 onboarding decisions remain immutable and do not yet have a correction or supersession workflow.
Sales and onboarding evidence is not yet included in Client Service Reports.

## Next

Implement Sales and Onboarding Evidence in Client Reporting V1. Reports must use authoritative,
bounded, role-safe evidence and must not claim revenue, ROI, marketing attribution, or website
performance Atlas cannot prove.
