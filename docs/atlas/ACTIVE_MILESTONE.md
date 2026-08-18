# Active Milestone: Operator Command Center V1

Status: completed by the milestone commit containing this document.

## Objective

Make Atlas's primary management experience tell an authorized operator what needs human
attention now, why, how urgent it is, the next valid action, where to perform it, and
what is healthy. This is a decision surface, not a generic dashboard.

The accepted baseline is commit `160648d`, which completes the operational Artwork
workflow through Campaign Readiness. Do not casually reopen that validated chain.

## Audit before implementation

Inventory existing attention/read models, Tasks, role projections, selected-Organization
rules, financial redaction, deadlines, and Campaign, Payment, Artwork, production, and
service relationships. Determine which conditions are safely derived from authoritative
state and which, if any, require a backend contract. Extend existing abstractions before
adding schema and never create a second source of truth.

Candidate conditions may include payment or confirmation waits, missing or overdue
Artwork, review/revision/print-release waits, existing production deadlines,
inconsistent records, and overdue Tasks only when current domain evidence supports the
condition. Do not invent workflow states, automation claims, deadlines, or urgency.

## Acceptance

- Needs-attention items show reason, human business context, urgency, next valid action,
  destination, and any real blocker.
- Healthy work is distinct and lower emphasis; urgent work is not buried under KPIs.
- Representative underlying workflow transitions update the projection correctly.
- Roles, selected Organization, multi-Organization isolation, financial redaction, safe
  errors, and no-raw-ID presentation remain intact.
- Independent and adversarial review pass, the complete validation gate passes, and one
  scoped local commit is created without pushing.

## Out of scope

Printer submission redesign, new production-package architecture, Sites Studio, client
portals, marketing automation, lead generation, CRM or billing redesign, AI assistants,
speculative task engines, and unrelated analytics. Fix only the smallest existing defect
that concretely blocks this milestone.

## Result

The primary dashboard is now an intervention-first operator brief over the existing
workflow, Service, Task, and progress read models. Cards show bounded human context,
urgency, semantic next actions, safe destinations, and explicit role or destination
blockers. Real browser acceptance proves payment-confirmation, Artwork-review,
revision-review, and print-release attention appears and disappears with authoritative
commands. No new workflow state or database relation was added.
