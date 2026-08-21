# Atlas Business Rules

## Rule notation

`MUST` is an invariant that cannot be bypassed. `MAY WITH OVERRIDE` requires the named role, a reason, and an audit event. All writes are organization-scoped and must revalidate rules on the server at the time of change; interface checks alone are insufficient.

Approved policy decisions are recorded in [FOUNDER_DECISIONS.md](./FOUNDER_DECISIONS.md).

## Advertiser contact email

Advertiser contact email is trimmed and retains its submitted case. It is at most 254 characters and contains exactly one `@`, no whitespace, a 1–64 character local part, and a 1–253 character domain. The local part cannot start or end with a period or contain consecutive periods. The domain must contain at least one period. Every domain label is 1–63 ASCII letters, digits, or hyphens and cannot begin or end with a hyphen. This explicit rule is shared by application and database validation; a library email validator is not the business-policy definition.

## Tenant and identity rules

1. Every business entity MUST belong to one Organization.
2. Every reference between tenant-owned entities MUST remain within the same Organization.
3. A user MUST have an active Organization Membership to access that organization's records.
4. An Advertiser-role membership MUST be restricted to explicitly linked advertiser records.
5. An Organization MUST always have at least one active Owner.
6. Role, membership, and advertiser-access changes MUST create audit events.
7. Tenant scope MUST apply to record reads, writes, search, exports, attachments, reports, unique constraints, and asynchronous work.

Example: a Campaign Slot from Organization A cannot be submitted in a Placement request for Organization B, even if its identifier is known.

## Advertiser rules

### Creation and duplicate review

- Advertiser represents a company, not a person.
- Name is required after trimming and normalization.
- Before creation, search the current organization for likely matches using normalized name plus available website domain, phone, and address.
- An exact or likely match MUST prompt selection of the existing advertiser or an explicit `not a duplicate` confirmation by an authorized staff role.
- A duplicate-review override MUST record candidate identifiers, actor, reason, and timestamp.
- An advertiser MUST NOT be copied merely to join a new campaign.

Example: “Smith Dental LLC” participating in three postcards remains one Advertiser with three Placements.

### Contacts and locations

- A primary contact/location, when set, MUST belong to the advertiser and be active.
- At most one contact and one location are primary at a time.
- Changing the primary record MUST atomically unset the previous primary.
- A placement MAY select one promoted advertiser location.
- Historical events retain references to inactive contacts/locations.

## Campaign rules

### Required validation

- Name, territory, product type, currency, product/publication date, and configured slot count are required before entering `Selling`.
- Slot count MUST be a positive integer.
- Mailing quantity MUST be a positive integer before production release. Zero is not production-ready.
- Costs MUST be non-negative integer cents.
- Dates MUST obey the approved sequence when present: sales deadline no later than artwork deadline, artwork deadline no later than proof deadline, proof deadline no later than print deadline, and print deadline no later than mail/publication date. Exceptional sequencing requires Administrator override, reason, and audit.
- A campaign cannot enter a production status while required operational gates are unsatisfied.

### Status transitions

| Current | Allowed next statuses | Gate |
|---|---|---|
| Draft | Selling, Canceled | Selling requires required fields and inventory configuration |
| Selling | Artwork Collection, Canceled | Normal progression begins after sales work; unsold slots may remain |
| Artwork Collection | Proofing, Selling, Canceled | Proofing requires artwork submitted for every active confirmed placement |
| Proofing | Ready for Print, Canceled | Ready for Print is available only through the dedicated production-release RPC; no generic transition or backward transition is accepted |
| Ready for Print | Sent to Printer, Canceled | Sent to Printer is available only through the dedicated printer-submission RPC and requires an immutable package; no generic transition or backward transition is accepted |
| Sent to Printer | Mailed or Published, Canceled | The immutable printer submission is preserved; later progression remains generic for Owner/Administrator |
| Mailed or Published | Completed | Mailing/publication confirmation required |
| Completed | — | Terminal in normal operation |
| Canceled | — | Terminal; restoration requires a future explicit policy |

`Ready for Print` requires an atomic authoritative release check:

- Campaign status is exactly `Proofing`, Campaign data is internally valid, mailing quantity is greater than zero, and configured slot count is 1-500.
- Actual slot count exactly matches configured slot count; every Slot is `Sold` and has exactly one active `Confirmed` Placement. Reserved is insufficient.
- House Ads, Available/Held/Reserved/Unavailable slots, relationship conflicts, and enabled-category conflicts block release.
- Every included Placement has one current `Print Ready` Artwork Package/Version, one approving current review, one matching immutable print-ready release, enough well-formed assets, and exact Storage objects with matching byte size and MIME type.
- Every included Placement has one full-sale-price payment requirement satisfied by cleared allocations net of reversals, or one valid immutable full waiver.
- Artwork and financial evidence conflicts fail closed.

`Sent to Printer` requires one immutable production package and records one immutable submission with the exact Campaign/release/package lineage, submitting membership, normalized method and printer name, optional external reference, request fingerprint, and timestamp. `Mailed or Published` records confirmation timestamp and evidence/reference. `Completed` requires mailed/published status and completion of required closeout processing.

Owner, Administrator, or Designer may release a Campaign to Ready for Print only through `release_campaign_to_ready_for_print`, create its package only through the accepted production-package orchestration, and mark it Sent to Printer only through `submit_campaign_to_printer`. Only Owner or Administrator may mark Mailed or Published and Completed. `transition_campaign_status` always denies both protected production edges, including after a competing dedicated operation wins the Campaign lock.

Automated status advancement is not approved; the system enforces gates when an authorized user advances status.

### Cancellation

- Canceling a Campaign MUST require reason, actor, and timestamp and create audit/activity events.
- All active holds and reservations MUST be canceled and their slots released unless financial/legal policy requires a temporary lock.
- Confirmed placements, sent invoices, successful payments, and approvals MUST remain in history.
- The cancellation workflow MUST surface outstanding/refundable financial obligations; campaign cancellation MUST NOT automatically erase, void, or refund them.
- A campaign at or beyond `Proofing` requires Administrator or Owner authority to cancel. Controlled cancellation preserves any immutable production-release evidence; there is no reopen workflow.

## Slot and placement rules

### Slot state consistency

| Slot status | Valid occupancy |
|---|---|
| Available | No active placement |
| Held | Exactly one Held placement with unexpired hold |
| Reserved | Exactly one Reserved placement |
| Sold | Exactly one Confirmed placement |
| House Ad | No active advertiser placement |
| Unavailable | No active placement |

- Occupancy MUST be enforced atomically to prevent concurrent double-booking.
- A slot MUST NOT have more than one active placement.
- A slot with a historical canceled/completed placement may be reused only when no active placement remains and campaign stage permits it.
- `Unavailable` requires a reason. Making an occupied slot unavailable first requires canceling or moving the active placement.
- `House Ad` is excluded from projected revenue and advertiser placement counts. Converting it to sellable inventory requires an authorized change and audit event.

### Hold

- Creating a hold requires advertiser, campaign, slot, salesperson, sale price, and future expiration.
- Hold expiration defaults to 72 hours after creation.
- Sales Manager or Administrator may extend a hold, but total elapsed hold time from original creation may not exceed seven days. Every extension requires a written reason and audit event.
- On expiration, the Placement becomes Canceled with reason `Hold expired`, the slot becomes Available, and activity/audit events are appended.
- Expiration processing MUST be idempotent and MUST recheck the placement is still Held before release.
- Extending a hold requires authorization, new expiration, reason, and audit.

### Reservation and confirmation

- Only an active Held placement may normally become Reserved; direct reservation is allowed only if organization policy explicitly permits it.
- Reserved requires a nonexpired hold or an atomic direct-reservation operation, plus successful exclusivity validation.
- Exactly one immutable payment requirement equal to 100% of Placement sale price is authoritative. No smaller percentage is configurable in Phase D.
- Only cleared receipt allocations count, and immutable reversals reduce net cleared value. An Owner or Administrator may instead record one immutable full-requirement waiver with a reason; Finance cannot waive.
- A Placement becomes Confirmed only through `confirm_reserved_placement` after financial satisfaction. Owner, Administrator, Sales Manager, or the Salesperson assigned to the Placement or Opportunity may invoke it. The operation atomically changes Placement `Reserved -> Confirmed`, Slot `Reserved -> Sold`, and Opportunity `Reserved -> Won`, records immutable evidence, and emits its first-success audit event.
- Canceling Held or Reserved placements releases the slot to Available unless the slot is independently marked Unavailable or House Ad.
- Canceling a Confirmed placement requires Sales Manager, Administrator, or Owner authority, a reason, and financial/artwork impact review.
- Canceled placements remain queryable and visible in history.

### Multiple slots

An advertiser MAY buy multiple slots in one campaign. Each slot requires a separate Placement because occupancy, price, artwork approval, salesperson attribution, and cancellation are placement-specific. Category exclusivity still applies across those placements.

### Salesperson reassignment

- Reassignment changes future responsibility without rewriting the original activity/audit actor.
- Reassignment requires the new salesperson to be an active membership in the same organization.
- The previous and new salesperson, reason, actor, and timestamp are audited.
- Historical commission ownership remains unchanged on reassignment. A commission transfer requires Administrator approval, reason, and audit event.

## Opportunity rules

### Stage transitions

| Stage | Normal next stages |
|---|---|
| New Lead | Contacted, Lost |
| Contacted | Follow-Up, Interested, Lost |
| Follow-Up | Contacted, Interested, Lost |
| Interested | Proposal Sent, Follow-Up, Lost |
| Proposal Sent | Reserved, Follow-Up, Won, Lost |
| Reserved | Won, Follow-Up, Lost |
| Won | Renewal Due |
| Lost | Follow-Up, Renewal Due |
| Renewal Due | Contacted, Interested, Lost |

- Advertiser and assigned salesperson are required at creation.
- Campaign is required before stage `Reserved` and before Placement creation.
- `Lost` requires a loss reason.
- `Won` requires at least one noncanceled Placement.
- Stage changes append activity and audit events.
- Renewal creates a new Opportunity linked to the source relationship; it does not reopen or overwrite the original sale.

## Category exclusivity rules

- Exclusivity is evaluated only when enabled for the Campaign.
- Before a Placement becomes Held, Reserved, or Confirmed, the system checks other active (`Held`, `Reserved`, or `Confirmed`) placements in that Campaign using the restricted category.
- Active, unexpired Holds participate in exclusivity until expiration or cancellation.
- Exclusivity prevents competing Advertisers in a restricted category; the same Advertiser may purchase additional allowed slots.
- Sales Manager, Administrator, or Owner MAY WITH OVERRIDE allow a conflict. The override requires the conflicting placements, category, reason, actor, timestamp, and an audit event.
- Canceling or expiring the conflicting placement removes the active restriction but preserves override history.

## Artwork rules

### Status transitions

| Current | Allowed next statuses | Required data |
|---|---|---|
| Not Requested | Requested | Request recipient and timestamp |
| Requested | Submitted | Submitted assets/version |
| Submitted | In Design, Proof Sent | Version/source assets |
| In Design | Proof Sent | New proof version |
| Proof Sent | Revision Requested, Approved | Sent version and recipient |
| Revision Requested | In Design, Proof Sent | Revision notes |
| Approved | In Design, Print Ready | Rework creates new version; Print Ready validates approved current version |
| Print Ready | In Design | Reopening requires reason and audit |

- Artwork Package belongs to one Placement.
- Each proof has a monotonically increasing positive version number.
- Proof content/version is immutable after creation.
- Approval records exact proof version, approver identity, timestamp, and notes.
- Proof approval authority is limited to an authorized Advertiser contact, Owner, or Administrator. A Designer may create and send proofs but MUST NOT approve on behalf of an Advertiser.
- An approved version MUST NOT be overwritten or silently replaced.
- Any revision after approval creates a new version, clears the package's effective approved/current match, changes status out of Approved/Print Ready, and requires new approval.
- Reused artwork is copied or referenced as source material into a new package version; prior approval does not approve the new placement.

## Task and timeline rules

- A Task may be relationless. When related, its type and identifier must be a complete same-Organization pair in the closed twelve-type taxonomy: Campaign, Advertiser, Opportunity, Placement, Artwork Package, Payment Receipt, Production Package, Printer Submission, Client, Client Service, Service Obligation, or Service Obligation Occurrence.
- A Task has one optional assignee. A new assignment requires an active same-Organization internal Membership backed by an active Profile and must satisfy the actor's exact role matrix. Advertisers are never assignable.
- `Completed` requires `completed_at` and forbids `canceled_at`; `Canceled` requires `canceled_at` and forbids `completed_at`; active states forbid both. Completed and Canceled Tasks cannot be changed or reopened in Phase F.
- `due_at` is optional. Overdue is derived only for Open or In Progress Tasks by comparing it with one statement-stable read instant; no overdue field is persisted.
- Manual, attention-derived, automation-handoff, and service-occurrence origins are explicit. Only attention-derived Tasks carry an opaque source-attention key. A service-occurrence Task instead requires one immutable Occurrence relation and a null attention key.
- Attention-to-Task conversion is deliberate and revalidates the caller's current F1 attention row. No automatic conversion occurs. A completed or canceled Task permits later recurrence.
- Every command is an authenticated SECURITY DEFINER boundary that resolves the active selected Organization and actor internally. Browser-supplied actor, role, and Organization authority are not trusted.
- Every valid deliberate command uses an operation UUID. First success produces exactly one immutable Task event and one immutable operation-evidence row; exact replay returns the recorded snapshot, changed reuse conflicts, and failed attempts do not consume the ID.
- Task history exposes only normalized summaries for all ten event types. Raw previous/new JSON and internal Membership, relation, operation, event, payment, production-evidence, and Storage identifiers are never returned.
- Urgent, overdue, and inactive-assignee follow-up are display/coordination concerns; they do not override Task or related-domain permissions. Unassigned and High-priority Tasks alone are not follow-up exceptions.
- Generic create/relation mutation supports Client, Client Service, and Service Obligation according to their authoritative role projections, but never accepts an Occurrence. Only the Owner/Administrator handoff command may create an Occurrence-related Task, and only active Owner/Administrator Memberships backed by active Profiles may be assigned to it.
- One active service-occurrence Task is allowed per Organization/Occurrence. A terminal Task permits later deliberate re-handoff only while the Occurrence remains Open. No Task is automatic, and Task assignment never grants visibility to a Client, Client Service, Obligation, or Occurrence.
- Task completion/cancellation and Occurrence satisfaction/waiver are independent in both directions. Neither command mutates, blocks, or supplies evidence for the other lifecycle.
- Advertiser timeline events are append-only and ordered by occurred timestamp, then stable identifier for ties.
- Calls, emails, and notes may be manually logged. Reservations, invoices, payments, artwork/proof events, approvals, campaign completion, and renewals generate system timeline events.

## Campaign health rules

Health is derived at read/report time and is never a manually entered percentage.

Inputs:

- Inventory readiness (30%): filled inventory divided by total slots excluding Unavailable slots. Confirmed advertiser placements and House Ads are filled; House Ads are not sold and generate no revenue.
- Outstanding balances from invoice balances.
- Active placements missing required artwork.
- Proofs sent but awaiting approval or with requested revisions.
- Proximity to sales, artwork, proof, print, and mail/publication deadlines.
- Printer submission confirmation.
- Mailing/publication confirmation.

The initial score is the weighted sum of Inventory readiness (30%), Payment readiness (25%), Artwork and proof readiness (25%), Deadline risk (10%), and Printer/mailing confirmation (10%). Component scores range from 0 through 100. Overall labels are `Healthy` for 80 through 100, `Needs Attention` for 60 through 79, and `At Risk` below 60. The calculation must expose both filled inventory and advertiser-sold inventory. A manual annotation MUST NOT replace derived facts.

## Validation and concurrency rules

- Advertiser email length limits are measured in Unicode code points in both application and database validation.
- Valid JSON numeric inputs that reach campaign RPC validation MUST use canonical unsigned integer syntax. A leading-zero token such as `01` is not legal JSON and is rejected by PostgreSQL's JSON parser before the RPC can run, so it cannot be mapped to `INVALID_CAMPAIGN`.
- All status transitions validate current status, target status, permissions, tenant scope, and required fields atomically.
- Invoice lifecycle, Payment state, and Aging state are independent dimensions; no single Invoice status may combine them. Payment and Aging states are recalculated from financial facts under [FINANCIAL_RULES.md](./FINANCIAL_RULES.md).
- Successful Payment value allocates proportionally across unpaid same-campaign Invoice Lines by default. Finance may manually reallocate with reason and audit history. Unapplied excess creates Advertiser Credit.
- Slot occupancy, exclusivity, invoice balance application, and refund totals require transactional/concurrency protection.
- Receipt, allocation, reversal, waiver, Placement confirmation, and Campaign release commands use organization-scoped operation IDs for exact retry. Reusing an operation ID with changed identity/payload conflicts. Requirement creation and receipt clearance use their accepted one-row exact-reuse semantics without operation IDs.
- The readiness read model is advisory and read-only. It cannot create release evidence or change status, and browser-calculated counts or amounts never authorize confirmation or release.
- User-facing validation errors identify the violated rule without exposing another tenant's data.

## Post-release production protection

- In `Ready for Print`, `Sent to Printer`, `Mailed or Published`, and `Completed`, meaningful Campaign Slot and Placement composition changes are blocked.
- Artwork Packages, Versions, Assets, review decisions, print-ready releases, and Placement artwork status are immutable in those protected forward states.
- New payment requirements and full waivers are blocked in protected forward states.
- A new allocation reversal is blocked exactly at `Ready for Print`; reversal policy beyond that state remains future work.
- Receipt recording, receipt clearance, and allocation remain allowed because they do not weaken the evidence used for release.
- Owner or Administrator may still use controlled cancellation. Historical release, package, package-asset, submission, and audit evidence survive cancellation, as does exact historical replay.

## Phase E production package and printer handoff

- One and only one immutable production package may exist for a Campaign Production Release. The first attempt requires a valid immutable Phase D release, Campaign status exactly `Ready for Print`, and an active Owner, Administrator, or Designer in the selected Organization.
- Package preparation downloads the actual private Storage bytes on the server, verifies exact MIME type and byte count, streams SHA-256 over those bytes, and then atomically re-locks and revalidates the Campaign-first source graph, advertiser snapshot, Storage object identifier/version/metadata, manifest digest, package fingerprint, parent, children, and one creation audit.
- The manifest contains `finished_width`, `finished_height`, `dimension_unit`, `bleed`, `safe_margin`, `printed_sides`, `color_mode`, `minimum_resolution_dpi`, `stock_substrate`, `finish_coating`, `output_profile`, `preferred_print_method`, `proof_type`, `quantity_tolerance_percent`, and printer-facing `notes`. Optional values are deterministic `null` values.
- Dimensions, bleed, safe margin, and quantity tolerance are canonical decimal strings validated with scaled-integer semantics. Printed sides and DPI are strict bounded integers. Byte totals use bigint-safe representation. Browser floating-point arithmetic never authorizes creation or submission.
- The package contains no financial/payment evidence, receipt or waiver evidence, customer contact data, or raw Storage path. Its immutable child evidence captures source Artwork Asset, exact Storage object identifier/version, deterministic sequences, logical export path, and SHA-256.
- Package reads and downloads are limited to Owner, Administrator, and Designer while current Campaign status is `Ready for Print`, `Sent to Printer`, `Mailed or Published`, or `Completed`. Cancellation blocks new reads/downloads. Manifest digest, aggregate count and bytes, current Storage evidence, and downloaded asset SHA-256 are reverified; download routes are private, no-store, `nosniff`, and mutation-free.
- Printer submission requires Campaign status exactly `Ready for Print`, the valid immutable release and package, and one of `email`, `printer_portal`, `secure_file_transfer`, or `other`. First success inserts one immutable submission, changes exactly `Ready for Print -> Sent to Printer`, and emits one `campaign.printer_submitted` audit with no generic status-change audit.
- Exact package or submission retry returns the historical first result without new evidence or audit, including after later progression or cancellation. Changed reuse of a successful operation ID conflicts. A failed transaction leaves no evidence and its operation ID remains retryable. A different operation for the same release/package cannot replace or resubmit it.
- Cancellation before submission preserves the package, assets, and package-created audit but blocks submission and new downloads. Cancellation after submission additionally preserves submission evidence and printer audit. No cancellation branch reopens, replaces, or deletes production evidence.
- Current advertiser display names may change after package creation; the manifest retains the historical advertiser-name snapshot. Protected artwork lineage cannot be changed in the normal released lifecycle, and Storage replacement is detected rather than silently accepted.

## Service catalog foundation

- A Service Definition means only that the Organization offers that type of service. It never enrolls a Client; enrollment exists only as a separate Client Service relationship.
- Service codes are immutable, Organization-unique machine identifiers matching `^[a-z][a-z0-9_]{0,63}$`. Invalid codes are rejected without case-folding, trimming, slugging, or punctuation replacement.
- Display names are NFKC-normalized, trimmed, safe plain text from 1 through 120 characters. Optional descriptions use the same safety policy from 1 through 1000 characters. Neither field permits controls or `<`/`>`.
- Every definition begins Draft. Allowed transitions are Draft to Active, Draft to Retired, and Active to Retired. Retired is terminal; definitions are neither deleted nor restored.
- Owner and Administrator may edit Draft/Active details, activate Draft, and retire Draft/Active definitions. Sales Manager may create and edit Draft definitions only. Finance, Designer, and Salesperson have read-only role projections; Advertiser/external Memberships are denied.
- Catalog commands use caller-generated Organization-scoped operation UUIDs, versioned SHA-256 request fingerprints, exact immutable result snapshots, and one immutable meaningful event on first success. Exact retry returns the recorded result; changed reuse conflicts; failures do not consume the UUID.
- Service Definitions contain no Client reference, obligation, occurrence, delivery evidence, pricing, billing, recurrence, cadence, SLA, external integration, feature flag, or generic configuration JSON. They never create Tasks and are not part of the Task relation taxonomy.

## Client Service engagement foundation

- A Client Service means only that one Client receives one Service Definition. The Client account owner remains relationship responsibility; the Client Service primary owner is delivery accountability; future obligation or Task assignment is individual operational work.
- Every relationship begins Draft with null owner, `started_on`, and `ended_on`. Exact statuses are Draft, Active, Paused, and Ended. Allowed edges are Draft to Active/Ended, Active to Paused/Ended, and Paused to Active/Ended. Ended is terminal and rows are never deleted.
- First activation sets `started_on` exactly once. Pause/resume preserve it. End sets `ended_on`; a Draft-ended row retains a null start, and an activated-ended row requires end on or after start. Commands accept no browser date. Activation/end capture one statement instant and derive the calendar date from the validated authoritative Organization timezone; invalid timezone fails closed.
- At most one non-ended Client Service may exist for one Organization, Client, and Service Definition. A partial unique index is the final concurrency backstop; ended history is unlimited.
- Create, owner assignment, activation, and resume require an Active Client. Pause may close operational activity after unexpected Client-state drift. End remains available for cleanup even when Client, definition, or historical owner state is no longer valid.
- Create and activation require an Active Service Definition. Resume also requires the definition to remain Active. Retirement never cascades, never blocks catalog retirement, and never removes or automatically changes an existing relationship; an affected relationship may still end.
- Delivery ownership may be assigned only by Owner or Administrator and only to an active same-Organization Owner/Administrator Membership backed by an active Profile. Draft may be unassigned. Active/Paused owner changes require a non-null eligible replacement. Ended is immutable. Historical owner inactivity is projected but does not erase or reassign lineage.
- A Client cannot archive while any Draft, Active, or Paused Client Service exists. Archive and all Client Service commands serialize on the Client row. No archive command automatically ends a relationship.
- Owner/Administrator see and operate all Client Services. Sales Manager sees all and may create Draft only. Finance sees Active/Paused/Ended. Designer sees none in the generic G2 read. Salesperson sees Active/Paused/Ended only for Clients they own as primary account owner. Advertiser/external access is denied.
- First-success create, owner, activate, pause, resume, and end commands append exactly one immutable normalized event and one immutable operation record. Exact operation replay returns its recorded snapshot, changed reuse conflicts, and failures do not consume the UUID.
- Client Service has an internal role-projected management UI, but the relationship itself still contains no occurrence/delivery evidence, pricing, billing, external integration, operational-attention state, or automatic Task creation. G3C permits a generic Task relation while delivery commitments remain represented separately by Service Obligations.

## Service Obligation schedule foundation

- A Service Obligation is a delivery commitment under one Client Service, not the catalog offer, enrollment relationship, occurrence, completion record, assignment, Task, or commercial term.
- Codes are immutable, match `^[a-z][a-z0-9_]{0,63}$`, and are unique within Organization and Client Service. Titles are canonical safe text of 1–160 characters; descriptions are null or canonical safe text of 1–1000 characters. Neither stores HTML or Markdown.
- Lifecycle is exactly Draft, Active, Retired. Draft may activate or retire; Active may retire; Retired is terminal. Draft schedule/title/description may change. Active title/description may change, but its schedule type and anchor may not. Replacement recurrence requires retirement plus a new code.
- Schedule types are exactly `one_time`, `weekly`, and `monthly`. One-time has only its anchor. Weekly uses anchor plus seven-day multiples. Monthly uses the original anchor calendar day in every target month and clamps a missing day to month end without drift. February 29 anchors clamp to February 28 in non-leap years and return to February 29 in leap years.
- `anchor_on` is an Organization-calendar business date, not an instant. Reads derive `next_due_on` from one captured statement instant and the authoritative Organization timezone. Invalid timezone configuration fails with `ORGANIZATION_TIMEZONE_INVALID`; UTC and server-local fallbacks are forbidden.
- Definition reads keep returning a non-retired one-time anchor as `next_due_on` without implying satisfaction; persisted Occurrences are the separate authority for due/resolution state. Retired Obligations return no next due date.
- Draft, Active, and Paused Client Services may hold Draft Obligations. Only Active services for Active Clients may activate them. Paused services retain Active Obligations but block new activation. Ended services block create/activate, preserve history, and allow explicit retirement cleanup. No cascade occurs on service end or Service Definition retirement.
- Owner/Administrator see all and may create, update according to lifecycle, activate, and retire. Sales Manager sees all and may create/edit Draft only. Account-owning Salespeople see Active identity only with no mutation. Finance, Designer, and Advertiser/external roles have no generic G3A read.
- Every successful command creates one immutable event and one immutable operation record. Exact operation replay returns its snapshot, changed reuse conflicts, and failed commands leave the UUID reusable.
- G3A creates no occurrence persistence, completion/delivery evidence, direct assignment, Task relation, operational attention, pricing/billing, SLA, cron/custom schedule, automation configuration, timezone override, or external integration.

## Service Obligation Occurrences and resolution evidence

- A Service Obligation Occurrence is one scheduled commitment that became due. Its immutable identity is Organization + Obligation + scheduled date, and creation snapshots only the Obligation code, current title, schedule type, and anchor date.
- Materialization derives scheduled dates in the database through the G3A helpers and persists only dates at or before Organization-local today. It creates at most 200 rows per command, orders dates deterministically, and reports authoritative `has_more`; upcoming work stays derived through `next_due_on`.
- Dates before Obligation activation are permanently skipped. A date during which the Client Service was paused for the entire Organization-local day is permanently skipped. A date is eligible when both the Obligation and Client Service were active for any non-zero portion of that day, including same-day activation, pause, resume, end, or retirement boundaries.
- A missed eligible active-period date remains recoverable after pause, end, or Obligation retirement. Those parent transitions never delete or automatically resolve an existing open occurrence.
- Occurrence status is exactly Open, Satisfied, or Waived. Open may transition once to Satisfied or Waived; both terminal states are immutable and no reopen or delete exists. Overdue is derived only for Open rows scheduled before Organization-local today; today is due, not overdue.
- Manual completion is a bounded human attestation recorded as immutable `manual_completion` evidence. It does not claim API success, external publication, artifact verification, or other adapter evidence. Waiver records a bounded reason and means only that the specific occurrence is intentionally excused; it does not satisfy or change the schedule.
- Occurrences have no assignee and never create a Human Task automatically. G3C permits an Owner/Administrator to create a separate deliberate Human Task handoff, without changing occurrence resolution authority, operational attention, delivery attempts, automation, pricing, billing, or external identifiers.

## Open questions requiring founder approval

1. Is direct `Available → Reserved` permitted, or is a Hold mandatory?
2. Can a campaign leave Selling with unsold slots, and how should those slots be finalized?
3. What future, separately authorized reopen workflow (if any) should supersede the current rule that Completed and Canceled campaigns are terminal?
4. What deadline windows and rules produce each Deadline Risk component score?
5. What exact formulas produce Payment, Artwork/proof, and Printer/mailing component scores?
6. Category override roles: should Sales Manager be permitted, or only Administrator/Owner?
