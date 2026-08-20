# Active Milestone: Reservation Concurrency Alignment

Status: completed by the milestone commit containing this document.

## Objective

Restore the authoritative concurrency baseline after Renewal Reservation Linkage introduced the
safe `RESERVATION_CONCURRENT_STATE_CHANGE` loser contract but the general harness still treated
that exact result as unsafe.

## Authoritative contract

Campaign transition and reservation commands retain their established role, selected-Organization,
state, and evidence rules. PostgreSQL may select either valid operation as the transaction victim
when their concurrent authority locks deadlock or serialize; both commands now map only deadlock or
serialization victims to the same retryable concurrent-state token.

The token remains a failure, never success, and is accepted only by the two concrete reservation
races that can emit it. Slot reduction and reservation are mutually exclusive and require exactly
one committed winner and one safe loser. Campaign transition and reservation may both commit when
they serialize in reservation-first order; otherwise at least one commits and any loser must return
its exact scenario-safe token. The committed-state assertions branch by outcome and prove singular
slot ownership, exact Campaign, Placement, Opportunity, and audit state, unchanged unrelated
Opportunity work, no operation or Task residue, and complete fixture cleanup.

## Acceptance

The full general concurrency harness passes through all reservation, cancellation, confirmation,
production, Client, Service, Obligation, Occurrence, Task, and Community Connect scenarios. The
dedicated Artwork, Renewal, and Membership/Organization harnesses also pass, and every disposable
fixture family is empty after cleanup.

## Next

Proceed to the role-projected Service Catalog UI using the accepted Service Definition and Client
Service architecture. Do not rebuild Service Operations or broaden Membership policy.
