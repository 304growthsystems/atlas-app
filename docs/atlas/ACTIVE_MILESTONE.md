# Active Milestone: Managed Lead Intake and Follow-Up V1

Status: completed by the product commit containing this document.

## Objective

Give explicitly delegated 304 Sales operators a private, accountable lead intake and follow-up
workspace without exposing a public endpoint or forcing generic managed-service leads into the
Direct Mail Opportunity aggregate.

## Decision

V1 is a narrow private managed-lead aggregate because the existing Opportunity model requires an
Advertiser and carries Direct Mail campaign, placement, value, and stage assumptions that do not
truthfully represent general managed-service demand. Access requires an active selected managed
relationship and assignment with `sales`, plus Administrator, Sales Manager, or Salesperson
effective authority. Every lead has an explicit eligible provider assignee.

Lead creation records normalized business/contact/source context and a required next follow-up
date. Contact attempts append immutable channel, outcome, safe summary, resulting stage, and next
follow-up evidence. Closed states have no future follow-up. The bounded read model derives overdue,
due-today, upcoming, current, and closed urgency with explicit completeness. Commands use opaque
keys, exact replay, changed-replay conflict, stale version, same-tick locks, and safe redaction.
There is no unauthenticated intake route.

## Acceptance

The committed schema passed a clean migration reset and 53 focused pgTAP assertions as part of the
119-assertion Client Experience checkpoint. Focused application coverage contributes to 105 passing
Vitest tests. The dedicated concurrency harness passed two scenarios covering exact concurrent
create replay and one-winner contact-attempt/stale-loser behavior with cleanup. TypeScript, scoped
ESLint, and `git diff --check` pass.

## Next

Define a deliberately versioned cross-product integration contract before connecting Atlas Core
to Sites Studio. Do not implement a 304 starter package until authoritative included services,
pricing, eligibility, and approval rules are supplied.
