# Active Milestone: Guided Won-Sale Service Onboarding Handoff V1

Status: completed by the product commit containing this document.

## Objective

Require an explicit sold-Service or no-onboarding decision after Won, then guide an authorized
operator through the existing atomic Service Delivery Playbook launch without weakening Client,
Service, owner, date, replay, or delegation authority.

## Decision

Service interests remain suggestions. A Won Opportunity now records one immutable decision:
`no_onboarding`, or `services_confirmed` with explicit active Service selections. The decision alone
creates no Client Service, obligation, Client Request, Task, billing, Direct Mail, Campaign, Artwork,
or production state.

Each selected Service is handed off separately through current Sales and Service Delivery authority.
The operator must choose an active Playbook version, eligible Owner or Administrator, and valid
Client-local first date. PostgreSQL composes the accepted Playbook transaction and records exact
Won Opportunity, Client, decision, Service, Playbook version/application, and Client Service lineage.

## Acceptance

The real managed-service Chromium journey confirms a suggested Service explicitly, completes its
Playbook handoff, verifies exact durable lineage and operational counts, then records a second Won
Opportunity as intentionally requiring no onboarding. Both paths remove active onboarding attention
truthfully, and final cleanup leaves zero namespaced Auth, Organization, operation, or Storage
residue.

Validation passed 21 focused application tests, all 162 Vitest files with 3,679 tests, ESLint,
TypeScript, production build, all 75 pgTAP files with 6,498 assertions, all 13 committed concurrency
harnesses, all 19 Chromium journeys in 4.6 minutes, and `git diff --check`. The database suite also
proves Playbook-generated Request lineage cannot be misclassified as sensitive payment-card text.

## Remaining Risks

V1 decisions are immutable and have no correction or supersession flow. An already-current Client
Service blocks a second handoff and requires a future explicit reconciliation path. The managed
onboarding portfolio and Client 360 lineage are authoritative database projections but are not yet
surfaced in those browser destinations.

## Next

Surface `get_managed_won_sale_onboarding_portfolio` in Managed Portfolio and
`get_client_sales_service_lineage` in Client 360 with the same complete-window, opaque destination,
scope-revocation, and no-attention semantics. Do not add automatic onboarding or infer a healthy
state from partial evaluation.
