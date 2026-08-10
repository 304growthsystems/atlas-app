# Atlas Founder Decisions

## FD-010 — Advertiser archival with active reservations

An advertiser cannot be archived while it has a Held, Reserved, or Confirmed placement. Staff must explicitly cancel those reservations first. Archived advertisers may be restored; all related opportunities, placements, and audit history remain intact.

Campaign cancellation requires explicit confirmation and a nonblank reason of at most 500 characters. In one transaction, all active placements are marked Canceled with that reason, related opportunities become Lost, and occupied slots are released only when no other active placement occupies them. Campaign, placement, opportunity, and actual slot-release audit events retain actor, timestamp, reason, and related identifiers. Repeated cancellation is rejected; Completed and Canceled campaigns cannot be reopened.

## FD-011 — Lifecycle authority and reporting visibility

Owner and Administrator may perform every valid campaign transition. Sales Manager may advance Draft through Selling and Artwork Collection to Proofing, and may cancel only before production (Draft, Selling, or Artwork Collection). Designer may move Proofing to Ready for Print and Ready for Print to Sent to Printer. Only Owner or Administrator may mark Mailed/Published or Completed, or cancel at/after Proofing. Campaign cost and gross-margin reporting is limited to Owner, Administrator, and Finance; sales roles receive sales/revenue metrics without cost breakdowns, and Designer receives no financial-margin or cost data.

The two generic production-handoff authorities described above are superseded by FD-017 and FD-019. Owner, Administrator, and Designer retain authority for `Proofing -> Ready for Print` only through the controlled release workflow and for `Ready for Print -> Sent to Printer` only through the controlled printer-submission workflow.

## Record conventions

This is the authoritative decision log for approved Project Atlas business policy. Each entry was adopted on **July 11, 2026**. A later change must add a superseding decision rather than silently rewriting historical rationale.

## FD-001 — Deposit-gated placement confirmation

**Decision:** A Placement becomes Confirmed when allocated net payments satisfy its required deposit. The default required deposit is 100% of Placement sale price, and an Organization may configure a smaller percentage. Owner or Administrator may override the requirement only with a written reason and audit event.

**Superseded for Phase D:** FD-016 fixes the authoritative requirement at the full Placement sale price and replaces partial deposit configuration and partial override with a single immutable full-requirement waiver.

**Reasoning:** Confirmation must represent measurable commercial commitment while allowing organizations to operate with a deposit model. A controlled override handles exceptional agreements without hiding them.

## FD-002 — Holds and projected revenue

**Decision:** Held Placements do not count toward Projected Revenue. An active, unexpired Hold blocks its Campaign Slot and participates in category exclusivity until expiration or cancellation.

**Reasoning:** A hold protects promised inventory without overstating forecast revenue from an uncommitted sale.

## FD-003 — Hold duration and extension

**Decision:** Holds expire after 72 hours by default. Sales Manager and Administrator may extend a Hold up to seven total days from original creation. Each extension requires a reason and audit event.

**Reasoning:** Time-limited holds balance salesperson flexibility with the need to return scarce shared inventory to market.

## FD-004 — Version 1 invoice campaign boundary

**Decision:** One Invoice may cover multiple Placements only when all belong to the same Organization, Advertiser, and Campaign. Version 1 invoices cannot span Campaigns.

**Reasoning:** Grouping same-campaign purchases supports common sales while keeping fulfillment, revenue attribution, allocation, and cancellation understandable.

## FD-005 — Placement-linked lines and payment allocation

**Decision:** Each Invoice Line Item remains linked to one Placement. Successful payments allocate proportionally across unpaid lines by default. Finance may manually change allocations with traceable reason/history. A Placement becomes Confirmed when its allocated net payments satisfy its required deposit.

**Superseded for Phase D confirmation:** FD-016 requires an explicit controlled confirmation operation after the full-sale-price requirement is financially satisfied or fully waived. Allocation alone does not change Placement, Slot, or Opportunity state.

**Reasoning:** Line-level allocation makes a multi-placement invoice compatible with deposit-based confirmation and campaign reporting while preserving Finance control for negotiated payment arrangements.

## FD-006 — Overpayments and Advertiser Credit

**Decision:** Successful value above an Invoice balance creates unapplied Advertiser Credit. It is not automatically refunded. Finance may apply it to a future Invoice or refund it under refund approval rules.

**Reasoning:** Preserving excess value as a traceable liability avoids losing money, creating negative invoice balances, or making an unapproved automatic refund.

## FD-007 — Estimated and actual campaign costs

**Decision:** Campaign stores estimated printing and postage. Actual costs are individual Campaign Expense records. Projected calculations use estimates; final calculations use actual expenses when available. No generic other-cost scalar competes with the actual expense ledger.

**Reasoning:** Separate estimates and actuals support planning and accurate closeout without double-counting or overwriting the original forecast.

## FD-008 — Independent invoice state dimensions

**Decision:** Invoice uses three dimensions: Lifecycle (`Draft`, `Sent`, `Void`), Payment state (`Unpaid`, `Partially Paid`, `Paid`, `Overpaid`, `Refunded`, `Partially Refunded`), and Aging state (`Current`, `Overdue`).

**Reasoning:** A single status cannot accurately represent combinations such as a sent, partially paid, overdue invoice. Independent dimensions remove that contradiction.

## FD-009 — Initial Campaign Health model

**Decision:** Campaign Health is derived from Inventory readiness (30%), Payment readiness (25%), Artwork/proof readiness (25%), Deadline risk (10%), and Printer/mailing confirmation (10%). Scores 80–100 are Healthy, 60–79 Need Attention, and below 60 are At Risk. Unavailable slots are excluded from inventory denominator. House Ads count as filled but not sold and generate no revenue.

**Reasoning:** Weighted operational dimensions produce an explainable signal while preserving the important distinction between inventory utilization and revenue-producing sales.

## FD-010 — Proof approval authority

**Decision:** An authorized Advertiser contact, Owner, or Administrator may approve a Proof. Designer may create and send Proofs but cannot approve on behalf of an Advertiser.

**Reasoning:** Approval must come from the customer or accountable organizational authority, while design and approval remain appropriately separated.

## FD-011 — Production transition authority

**Decision:** Owner, Administrator, and Designer may mark Ready for Print after all gates and may mark Sent to Printer. Only Owner and Administrator may mark Mailed or Published and Completed.

**Clarification:** FD-017 supersedes the mutation path for marking Ready for Print, and FD-019 supersedes the mutation path for marking Sent to Printer. The same three roles retain authority, but each protected edge requires its dedicated evidence-writing workflow; the generic campaign-transition path is forbidden.

**Reasoning:** Designers can control artwork/production handoff, while fulfillment confirmation and final organizational closeout remain accountable operational decisions.

## FD-012 — Salesperson reassignment and commission ownership

**Decision:** Reassignment changes future responsibility but not historical commission ownership. Commission transfer requires Administrator approval, reason, and audit event.

**Reasoning:** Operational ownership must be movable without silently rewriting compensation history.

## FD-013 — Refund approval threshold

**Decision:** Finance may issue refunds up to the Organization-configured threshold, initially $500 (`50,000` cents). Refunds above the threshold and every full-Invoice refund require Owner or Administrator approval.

**Reasoning:** Finance needs authority for routine corrections, while large or total reversals receive higher-level review. Storing the threshold in cents follows Atlas monetary rules.

## FD-014 — Multi-advertiser portal users

**Decision:** One portal User may represent multiple Advertisers through separate Advertiser Portal Memberships. Every portal operation requires an explicit Advertiser context and prevents cross-advertiser leakage.

**Reasoning:** Real people may manage several businesses, but convenience cannot weaken tenant or advertiser-level isolation.

## FD-015 — Multiple slots and exclusivity

**Decision:** One Advertiser may purchase multiple Campaign Slots in the same Campaign. Category exclusivity blocks competing Advertisers in the restricted category, not additional allowed inventory for the same Advertiser.

**Reasoning:** Exclusivity protects a buyer from category competitors; it is not intended to prevent that buyer from purchasing a larger share of available inventory.

## FD-016 - Phase D financial satisfaction and Placement confirmation

**Decision:** Each eligible Reserved Placement has one immutable payment requirement equal to 100% of its authoritative sale price. Only cleared receipt value allocated to that requirement counts; append-only allocation reversals reduce the net cleared amount. Owner or Administrator may create one immutable full-requirement waiver with a written reason. Finance may create requirements, record and clear receipts, allocate receipts, and record reversals, but Finance cannot waive a requirement. Financial evidence conflicts fail closed.

A Placement becomes Confirmed only through `confirm_reserved_placement`. Owner, Administrator, Sales Manager, or the Salesperson assigned to either the Placement or its Opportunity may invoke it. The operation atomically changes Placement `Reserved -> Confirmed`, Slot `Reserved -> Sold`, and Opportunity `Reserved -> Won`, records immutable confirmation evidence, and emits one first-success audit event. Reserved is insufficient for production. Exact operation-ID retry returns the recorded result; a reused operation ID with another Placement conflicts.

**Reasoning:** Full-price, append-only evidence makes the production gate reproducible. Separating financial management, waiver authority, and confirmation prevents receipt entry or browser calculations from silently becoming sales-state authority.

## FD-017 - Phase D campaign production release

**Decision:** A first production release is allowed only from Proofing, through `release_campaign_to_ready_for_print`, by an active selected-workspace Owner, Administrator, or Designer. The generic campaign transition cannot perform `Proofing -> Ready for Print`, even when release evidence exists.

Release requires authoritative campaign data, including mailing quantity greater than zero; 1-500 configured slots matching the actual slot count; every slot Sold with exactly one Confirmed Placement; no House Ads or other unsupported slot states; no category conflict; current approved print-ready artwork with exact Storage-object byte-size and MIME-type integrity; and every Placement financially satisfied or validly fully waived. Artwork or financial evidence conflicts fail closed. The transaction locks and rechecks the evidence graph, records one immutable production-release row and one audit event, and changes the Campaign exactly from `Proofing -> Ready for Print`. Exact operation-ID retry returns the historical result.

**Reasoning:** An advisory readiness view can guide an operator but cannot authorize a release. Only the dedicated atomic workflow can preserve a trustworthy production boundary under retries and races.

## FD-018 - Phase D protected lifecycle and first-release limits

**Decision:** While a released Campaign is in `Ready for Print`, `Sent to Printer`, `Mailed or Published`, or `Completed`, its slot/Placement composition and artwork evidence are immutable, and no new payment requirement or waiver may be created. A new allocation reversal is blocked exactly at `Ready for Print`; policy for reversals after later forward states is future work. Receipts, receipt clearances, and allocations may still be recorded because they do not invalidate the accepted release. Owner or Administrator may use controlled campaign cancellation; release evidence survives cancellation and exact historical replay remains available.

House Ads are unsupported for the first production release. Phase D defines no reopen workflow; Canceled and Completed remain terminal. Designer and Sales Manager readiness views expose only coarse financial readiness, never amounts or financial-evidence identity.

**Reasoning:** Release must remain durable without preventing valid post-release bookkeeping. Narrow guards protect the evidence that justified production while leaving later reversal policy and any future House Ad or reopen workflow explicit future decisions.

## FD-019 - Phase E production package and printer handoff

**Decision:** Each immutable Phase D Campaign Production Release may have exactly one immutable production package. First creation is allowed only while the Campaign is exactly `Ready for Print`, by an active selected-workspace Owner, Administrator, or Designer. The package contains a deterministic manifest and ordered asset evidence: structured manufacturing specifications, printer-facing production notes, exact released artwork lineage, exact private Storage object identifier and version, byte count and MIME type, one SHA-256 digest per asset, a manifest SHA-256 digest, and a package fingerprint over the manifest digest and ordered asset evidence. Optional specifications are deterministic `null` values. Financial/payment evidence, customer contact data, and raw Storage paths are excluded.

Exact operation-ID replay returns the historical package without re-downloading or rehashing assets, inserting evidence, or creating another audit event. Changed reuse conflicts. Package replacement, reopening, and re-release are unsupported. The first export surface is one integrity-checked manifest download plus individually integrity-checked asset downloads through trusted server routes; ZIP is deferred. Cancellation preserves immutable evidence but blocks new downloads and printer submission. An already-authorized in-flight download may finish if cancellation commits afterward.

After a valid package exists, the same three production roles may record exactly one immutable manual printer submission through `submit_campaign_to_printer`. Accepted methods are `email`, `printer_portal`, `secure_file_transfer`, and `other`. The submission records exact Campaign/release/package lineage, submitting membership, normalized method and printer name, optional normalized external reference, request fingerprint, timestamp, and fixed `Ready for Print -> Sent to Printer` edge. First success atomically records evidence, advances the Campaign, and emits one `campaign.printer_submitted` audit event; the generic status RPC and direct Campaign update cannot perform this edge. Exact replay remains historical after later progression or cancellation; resubmission is unsupported.

**Reasoning:** A single immutable package and submission make the handoff reproducible, attributable, and race-safe without introducing a vendor subsystem. The controlled forward path is `Proofing -> release -> Ready for Print -> package -> secure manifest/assets -> printer submission -> Sent to Printer -> Mailed or Published -> Completed`.

**Accepted limitations and future work:** House Ads, reopen/re-release, package replacement, resubmission, ZIP export, printer/vendor APIs, USPS or other mailing integration, mailing-list export, shipment tracking, automated notifications, production scheduling, and printer vendor/account management are unsupported. A per-asset server download may materialize one Blob of up to 100 MiB. Privileged infrastructure administrators must protect private Storage.

## FD-020 - Phase F operational attention and Human Tasks

**Decision:** Operational attention is a derived, ephemeral projection of authoritative workflow state. Human Tasks are durable operator-owned work records. Atlas does not automatically convert attention into Tasks: an operator must deliberately create a Task from a currently visible attention condition. At most one active attention-derived Task may exist for the same Organization and condition; completing or canceling it preserves history and permits a later recurrence to produce a new active Task.

A Task has exactly one optional assignee, one optional domain relation, `Open`, `In Progress`, `Completed`, or `Canceled` status, and `Normal`, `High`, or `Urgent` priority. Phase F has no reopen command. Overdue is derived from `due_at` at read time and is never persisted. Relations use domain-specific selectors; raw relation UUIDs are not a user-facing selection mechanism. Assignment remains a bounded, role-safe projection of active internal Memberships backed by active Profiles.

Every Task command uses a client-generated operation ID for exact retry, creates one immutable normalized domain event and one immutable operation-evidence row on first success, and rejects changed reuse. The Command Center presents Workflow Attention and Task Follow-Up as separate sections and counts. Task Follow-Up covers overdue, urgent, or inactive-assignee durable Tasks and cannot create another Task. Phase F introduces no generic `system_handled`, `waiting_external`, or `human_required` taxonomy.

**Reasoning:** Keeping derived workflow conditions separate from durable human commitments avoids stale automation artifacts and Task-to-Task loops, while deliberate conversion, immutable evidence, and role-safe projections preserve operator accountability without exposing hidden tenant, financial, production, or evidence data.

## FD-021 - Phase G Client Service engagement foundation

**Decision:** A Client Service is the Organization-scoped relationship that one Client receives one Service Definition. It is distinct from the catalog definition, Client account ownership, and future obligation/Task assignment. Its closed lifecycle is Draft, Active, Paused, and terminal Ended, with only Draft to Active/Ended, Active to Paused/Ended, and Paused to Active/Ended transitions. At most one non-ended engagement exists for one Client and definition; ended history is unlimited.

First activation and end derive their business-effective dates from one captured statement instant in the validated authoritative Organization timezone. Browser dates, backdating, scheduling, and silent timezone fallback are prohibited. Delivery ownership is nullable only in Draft and may be assigned by Owner/Administrator only to active Owner/Administrator Memberships backed by active Profiles. Historical inactivity remains visible and never causes automatic reassignment.

An Active Client and Active definition are required to create and activate. Resume additionally requires both to remain Active and the owner to remain eligible. Definition retirement never cascades or blocks retirement: Active/Paused relationships survive, Draft activation and Paused resume are blocked, and end remains available. Any Draft/Active/Paused relationship blocks Client archive under the common Client-row serialization lock; archive never ends services automatically.

Every successful command produces one immutable event and domain-specific idempotency evidence. G2 deliberately adds no obligations, occurrences, delivery attempts, pricing, billing, cadence, recurrence, external integration, Task relation, Client Service UI, or Command Center attention.

## FD-022 - Service Obligation schedule foundation

**Decision:** A Service Obligation is the durable delivery commitment under one Client Service. Its closed lifecycle is Draft, Active, and terminal Retired. Its closed schedule taxonomy is one-time, weekly, and monthly; monthly recurrence derives every target month from the original anchor day and clamps missing days to calendar month end without drift. An Active schedule is immutable and must be replaced through retire-and-recreate with a new code.

**Reasoning:** Separating the contractual schedule definition from the Client Service relationship and from future persisted occurrences prevents catalog/enrollment semantics from being rewritten and makes recurrence deterministic before execution evidence depends on it. Organization-calendar dates avoid UTC-boundary errors. Keeping service-level accountability on the Client Service avoids premature assignment semantics.

**Boundary:** Paused Client Services retain Active Obligations but block new activation; future occurrence materialization is suppressed while paused. Ended services preserve Obligation history and allow retirement cleanup without cascade. Service Definition retirement does not rewrite an established relationship or its schedules. G3A adds no occurrence table, completion/delivery evidence, Task relation, operational attention, assignment, pricing/billing, cron/custom recurrence, automation, timezone override, external integration, or UI.

## FD-023 - Service Obligation Occurrence materialization and human resolution

**Decision:** Persist an Occurrence only for an eligible scheduled date at or before Organization-local today. Pre-Obligation-activation dates and dates for which the Client Service was paused for the entire local day are permanently suppressed. Any non-zero same-day overlap of both active windows preserves the commitment and permits later recovery. A command creates at most 200 new rows and returns authoritative `has_more`.

**Reasoning:** Immutable lifecycle event timestamps and the Organization timezone can distinguish a genuinely missed commitment from a date that was never contractually active. A zero-day future horizon keeps upcoming work in the schedule definition, while bounded recovery avoids silent historical loss and unbounded sweeps. Unique scheduled identity and exact operation replay make concurrent materializers singular.

**Boundary:** Occurrences are only Open, Satisfied, or Waived. Manual completion is a trusted internal human attestation, not external verification; waiver excuses only one occurrence. Existing open occurrences survive parent pause/end and Obligation retirement. G3B adds no assignee, Task or Task relation, attention, external adapter/delivery attempt, automation, pricing/billing, arbitrary scheduling, or UI.

**Reasoning:** A narrow, auditable engagement relationship establishes authoritative lifecycle and accountability without prematurely conflating catalog identity, commercial terms, scheduled work, delivery proof, or operational attention. Requiring an Active definition for resume is the accepted founder decision: a paused engagement whose definition is retired may only end.

## FD-024 - Deliberate Service Occurrence Task handoff

**Decision:** Extend the closed Human Task relation taxonomy with Client, Client Service, Service Obligation, and Service Obligation Occurrence, and add the `service_occurrence` origin. Occurrence relations are reserved for a dedicated Owner/Administrator-only command. Such a Task always has one immutable Occurrence relation and no attention key. At most one is active for an Organization/Occurrence; completing or canceling it permits a later deliberate handoff while the Occurrence remains Open.

**Authority:** A Task is never an authorization grant to its relation. Generic Client, Client Service, and Obligation relations follow the accepted G1B/G2/G3A role projections. Occurrence display follows G3B. Current G3C handoff assignees are limited to active Owner/Administrator Memberships backed by active Profiles, and the narrow options projection returns only Membership ID, safe display name, and role.

**Boundary:** No Task is created automatically. Task priority, due date, and assignee are deliberate and are not derived from occurrence overdue/schedule/ownership. Task completion/cancellation never satisfies or waives an Occurrence; Occurrence satisfaction/waiver never completes or cancels a Task. G3C changes neither G3B occurrence DTO/resolution authority nor F1 attention, and adds no service attention, external automation, pricing/billing, generic Service Operator role, or Client Operations UI.
