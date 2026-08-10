# Atlas Business Domain Model

## Purpose and conventions

This document defines the business entities and relationships for Atlas. It is persistence-technology neutral. Unless explicitly described as global reference data, every business record is scoped to exactly one `Organization`.

Approved policy decisions are recorded in [FOUNDER_DECISIONS.md](./FOUNDER_DECISIONS.md).

Identifiers are immutable opaque values. Timestamps include a timezone and are stored in UTC. Currency amounts are integer cents paired with a currency code. Records that must remain in history are archived, voided, canceled, or otherwise status-transitioned rather than hard-deleted.

## Tenant boundary and identity

### Organization

The top-level account and data-isolation boundary. `304 Biz Connect` is the initial organization.

Required attributes: identifier, legal/display name, default currency, timezone, refund approval threshold cents (initially 50,000 cents), status, created timestamp, and updated timestamp.

Invariants:

- Every tenant-owned record carries an organization identifier.
- References between tenant-owned records must have the same organization identifier.
- Queries, uniqueness constraints, authorization checks, audit events, background jobs, exports, and file access must all enforce organization scope.
- Organization identifiers must be resolved from trusted membership/session context, never accepted unchecked from browser input.

### User

A human identity that may participate in multiple organizations. A user is not itself tenant-owned.

Required attributes: identifier, display name, normalized email, identity status, created timestamp, and updated timestamp.

### Organization Membership

Joins a User to an Organization and assigns one role in that organization: `Owner`, `Administrator`, `Sales Manager`, `Salesperson`, `Designer`, `Finance`, or `Advertiser`.

Required attributes: identifier, organization, user, role, membership status, joined timestamp, and optional advertiser access assignment.

Relationships and rules:

- A user may have one membership per organization.
- An organization has one or more memberships and must retain at least one active Owner.
- An Advertiser-role membership receives portal access only through one or more Advertiser Portal Membership records. This does not convert the user into an Advertiser entity.
- Role changes are audited.

### Advertiser Portal Membership

Grants one Organization Membership with the `Advertiser` role access to exactly one Advertiser. Required attributes: identifier, organization, organization membership, advertiser, status, granted by, granted timestamp, and revoked timestamp when applicable.

A portal user may have multiple Advertiser Portal Memberships. Each grant is separate, same-organization, revocable, and audited. Every portal request operates in an explicit advertiser context selected from active grants; access to one advertiser never implies access to another.

## Client identity and Advertiser aggregate

### Client

A Client is the broad Organization-owned business/customer identity. A business may be a Client only, a Client with the Advertiser subtype, or a Client with one or more managed-service engagements. Client identity itself creates no service enrollment, billing, portal, or managed-service semantics.

Client identity uses an immutable UUID, Organization, canonical display name, deterministic normalized name, independent `Active` or `Archived` status, and timestamps. Canonical names are NFKC-normalized, trimmed, 1–160 characters, and contain neither control characters nor HTML delimiters. Normalized names are the lowercase canonical name and are unique within one Organization.

Every existing and newly created Advertiser has the same UUID and Organization as exactly one Client. Client is the conceptual canonical shared identity; the retained Advertiser name fields are compatibility mirrors for Phase A–F readers. Existing Advertiser creation and update commands keep the two copies synchronized atomically. Advertiser lifecycle remains independent: G1A initializes all backfilled Clients as Active, and archiving or reactivating advertising participation does not change Client status.

G1A adds required same-ID Client ownership to existing Advertiser Contacts and Advertiser Locations while keeping their required `advertiser_id` relationships unchanged. Consequently, service-only Client contacts and locations are deliberately impossible until a later access-model cutover.

Security boundary: `clients` has RLS enabled, no policies, and no direct browser or service-role table privileges. Controlled RPCs provide role-projected Client reads and mutations. Client Contacts and Locations support standalone managed-service Clients without creating an Advertiser subtype.

### Service Definition

A Service Definition states that the Organization offers a type of service. It is catalog identity only. It does not state that any Client receives the service; that relationship belongs to the separate Client Service domain.

Required attributes are an immutable UUID, Organization, immutable stable machine `code`, display `name`, optional plain-text `description`, lifecycle `status`, and timestamps. Code is Organization-unique and must match `^[a-z][a-z0-9_]{0,63}$`; invalid input is rejected rather than silently rewritten. Names are canonical NFKC, trimmed, 1-120 characters, and exclude control characters and HTML delimiters. Descriptions, when present, use the same canonical plain-text rules and are 1-1000 characters.

The lifecycle is `Draft -> Active`, `Draft -> Retired`, or `Active -> Retired`. Retired is terminal. Name and description may be edited while Draft or Active subject to role authority; retired definitions are read-only. Definitions are never deleted and their codes never change.

Service Definitions contain no Client reference, enrollment, obligation, occurrence, delivery evidence, price, currency, billing interval, recurrence, cadence, SLA, external identifier, feature flag, or generic configuration/settings/metadata JSON. They are not Task relations and lifecycle commands create no Tasks. Immutable Service Definition events and operation evidence record meaningful catalog changes and idempotent command results behind controlled RPCs.

### Client Service

A Client Service states only that one Organization Client receives one Organization Service Definition. It is a lifecycle relationship, not catalog identity, a commercial agreement, an obligation, a recurring occurrence, delivery evidence, or operational attention. G3C permits it as a generic Human Task relation without adding Task state to the Client Service.

Required attributes are an immutable UUID, Organization, Client, Service Definition, lifecycle status, optional primary delivery-owner Membership, Organization-local `started_on` and `ended_on` business dates, and evidence timestamps. All three relationships use composite Organization lineage. At most one non-ended (`Draft`, `Active`, or `Paused`) relationship may exist for one Organization/Client/Service Definition; unlimited ended history is retained.

Every Client Service begins `Draft` without an owner or effective dates. Allowed transitions are `Draft -> Active`, `Draft -> Ended`, `Active -> Paused`, `Active -> Ended`, `Paused -> Active`, and `Paused -> Ended`. Ended is terminal. First activation sets `started_on` once; pause and resume preserve it; end sets `ended_on`. Effective dates are derived from one captured statement instant in the authoritative Organization timezone. Browser-supplied dates, backdating, future scheduling, UTC fallback, and server-local fallback are prohibited.

The primary service owner represents delivery accountability and is distinct from the Client account owner and any future obligation or Task assignee. Assignment requires an active same-Organization Owner or Administrator Membership backed by an active Profile. A Draft may be unassigned; Active and Paused services must retain an owner. Later Membership/Profile inactivity remains visible as historical inactive ownership and never triggers automatic reassignment.

Creating a Draft requires an Active Client and Active Service Definition. Activation and resume revalidate the Client, definition, and owner. Retiring a definition never cascades: existing Active/Paused relationships survive, but a Draft cannot activate and a Paused relationship cannot resume after retirement; every non-ended relationship may still end. A Client cannot archive while any Draft, Active, or Paused Client Service exists, and archive never ends services automatically.

Client Service commands use Organization-scoped operation UUIDs, versioned SHA-256 fingerprints, exact result snapshots, immutable event lineage, and one event on first success. Exact replay returns the stored result, changed reuse conflicts, and failure leaves the UUID reusable. The Client Service row intentionally contains no price, currency, billing, cadence, recurrence, SLA, configuration JSON, occurrence, delivery attempt, external identifier, note blob, Task link, or Command Center attention state.

### Service Obligation

A Service Obligation is a durable one-time or repeatable delivery commitment under exactly one Client Service. The Service Definition describes what the Organization offers; the Client Service records that a Client receives it; the Obligation defines a promised schedule. A Service Obligation Occurrence represents one particular scheduled instance that has become due. G3A itself created no occurrence or Task; G3B adds the separate occurrence evidence model without changing the definition lifecycle or Task taxonomy.

Required attributes are immutable UUID/Organization/Client Service lineage, an immutable Client-Service-scoped code matching `^[a-z][a-z0-9_]{0,63}$`, a canonical 1–160 character title, optional canonical 1–1000 character description, lifecycle status, closed schedule type, anchor business date, and evidence timestamps. Text is NFKC-normalized and trimmed and rejects controls and HTML delimiters. There is no assignee or direct owner: the Client Service primary owner remains accountable at service level.

The closed lifecycle is `Draft`, `Active`, and terminal `Retired`. Allowed transitions are `Draft -> Active`, `Draft -> Retired`, and `Active -> Retired`. Draft title, description, schedule type, and anchor may change. Active title and description may change, but schedule type and anchor are immutable. Changing an authoritative recurrence requires retiring the Obligation and creating a replacement with a new code.

Every schedule has a `schedule_type` and Organization-calendar `anchor_on`; the anchor is a date, never a UTC instant. `one_time` schedules only the anchor. `weekly` schedules anchor plus `7 * n` days for integer `n >= 0`. `monthly` derives each target month directly from the original anchor day and clamps a missing day to that month's final calendar day. Thus January 31 produces February 28/29, March 31, and April 30 without drift; a February 29 anchor clamps to February 28 in non-leap years and returns to February 29 in leap years. Business-day adjustment is not supported.

The authoritative SQL schedule helpers determine membership and the next date on or after a supplied business date. Reads capture statement time once, resolve the current date in the Organization timezone, and reject invalid timezone configuration with `ORGANIZATION_TIMEZONE_INVALID`; browser and server-local clocks are never authoritative. The definition projection continues to expose its schedule-only `next_due_on` contract independently of occurrence status, while the occurrence projection is authoritative for persisted due and terminal state. Retired definition rows project no next due date.

Draft, Active, and Paused Client Services may hold new Draft Obligation definitions. Only an Active Client Service for an Active Client may activate one. Paused services retain Active Obligations but cannot activate new ones; future occurrence materialization must be suppressed while paused. Ended services accept no new definitions or activation, preserve history, and permit explicit retirement cleanup without cascade. Service Definition retirement never rewrites an established Client Service or its Obligations; activation under an already-active relationship and future schedule meaning depend on the relationship, not current catalog availability.

Commands use one immutable event (`created`, `details_updated`, `schedule_updated`, `activated`, or `retired`) plus Organization-scoped operation evidence with a v1 SHA-256 request fingerprint, exact result snapshot, and exact event lineage. Exact replay returns stored results, changed reuse conflicts, failure consumes nothing, and concurrent first success is singular. The G3A domain contains no occurrence table, completion state/evidence, assignment, Task relation, operational attention, pricing/billing, SLA, cron/configuration, automation, timezone override, or external resource identifier.

### Service Obligation Occurrence

An Occurrence belongs tenant-safely to one Service Obligation and its Client Service. `(organization_id, service_obligation_id, scheduled_on)` is unique. Its narrow immutable snapshots preserve the Obligation code, title at materialization, schedule type, and anchor; Client identity, catalog display, owners, pricing, and external state are deliberately not copied.

Materialization captures one statement timestamp and the Organization timezone, then reuses the G3A recurrence helpers. It never accepts a browser-supplied through-date and never persists future dates. Lifecycle event instants are intersected with each Organization-local day: pre-activation and wholly paused dates are suppressed, while any non-zero overlap of both active windows makes the commitment eligible. This preserves late recovery of missed active-period dates even after the current parent or Obligation becomes terminal. A command creates at most 200 missing rows and stores exact replay evidence plus normalized ordered lineage to each created occurrence.

The closed lifecycle is `open -> satisfied` or `open -> waived`. Status and terminal timestamps are constrained against impossible combinations. Satisfaction creates exactly one immutable `manual_completion` human attestation; waiver creates exactly one immutable `waiver` reason. Neither is external verification. Existing open rows survive parent pause/end and Obligation retirement. G3C adds a deliberate Task handoff relation, but no occurrence assignment, automatic Task, attention item, external automation/delivery evidence, pricing, or billing.

### Advertiser

A Client subtype for a business or company that participates in advertising. It is not an individual contact and is not recreated for each campaign. Its identifier remains the advertising identity referenced throughout Campaign, Placement, finance, artwork, production, Opportunity, and Task behavior.

Required attributes: identifier, organization, legal/display name, normalized name, status, optional category, primary contact reference, primary location reference, created timestamp, and updated timestamp.

Relationships:

- Has many Advertiser Contacts and Advertiser Locations.
- Has zero or one primary contact and zero or one primary location; each referenced primary must belong to that advertiser.
- Has many Opportunities, Placements, Artwork Packages, Invoices, Tasks, and Activity Events.
- May have more than one placement in a campaign when campaign rules allow it.

Duplicate prevention uses an organization-scoped review of normalized name, website/domain, phone number, and address. A suspected duplicate blocks silent creation but permits an authorized user to confirm that the businesses are distinct. Participation in another campaign is never a reason to duplicate an advertiser.

### Advertiser Contact

An individual associated with an Advertiser.

Attributes include name, title, email, phone, communication preferences, active flag, and timestamps. Contact information remains organization-scoped through its advertiser. Removing a contact from active use must not erase historical attribution.

### Advertiser Location

A physical or service location operated by an Advertiser.

Attributes include label, address fields, phone, website, service area, active flag, and timestamps. A placement may optionally identify the location it promotes. Multiple locations never require duplicate advertiser records.

### Advertiser Category

An organization-scoped classification used for reporting and campaign exclusivity. An advertiser may need more than one category; if supported, a Placement must identify the single category evaluated for that campaign. Category vocabulary and multi-category behavior are open questions.

## Sales and campaign aggregate

### Campaign

A shared advertising product owned by one Organization.

Product types include `Postcard`, `Community Magazine`, `Coupon Book`, `Chamber Guide`, `Sponsorship Package`, and future organization-configured formats.

Required attributes:

- Identifier, organization, name, territory, product type, status
- Mail/publication date, sales deadline, artwork deadline, proof deadline, print deadline
- Mailing quantity
- Estimated printing cost cents, estimated postage cost cents, currency
- Category-exclusivity enabled flag
- Configured slot count
- Created and updated timestamps

Campaign status is one of `Draft`, `Selling`, `Artwork Collection`, `Proofing`, `Ready for Print`, `Sent to Printer`, `Mailed or Published`, `Completed`, or `Canceled`.

A Campaign has many Campaign Slots, Placements, Opportunities, Invoices, Tasks, expenses, activity events, and audit events.

### Campaign Slot

A defined inventory position within one Campaign.

Required attributes: identifier, organization, campaign, position identifier, side/section/placement area, size, standard price cents, currency, status, notes, and timestamps.

Status is one of `Available`, `Held`, `Reserved`, `Sold`, `House Ad`, or `Unavailable`.

Invariants:

- Position identifier is unique within a campaign.
- Slot currency matches campaign currency.
- A slot has at most one active Placement (`Held`, `Reserved`, or `Confirmed`) at a time.
- `House Ad` and `Unavailable` slots have no active advertiser placement.
- Slot status is derived from or transactionally synchronized with its active placement; contradictory combinations are invalid.

### Opportunity

A possible advertising sale.

Required attributes: identifier, organization, advertiser, optional campaign, assigned salesperson membership, stage, estimated value cents/currency, next-follow-up date, outcome details, timestamps, and activity history.

Stages: `New Lead`, `Contacted`, `Follow-Up`, `Interested`, `Proposal Sent`, `Reserved`, `Won`, `Lost`, and `Renewal Due`.

An Opportunity may produce one or more Placements only after advertiser and campaign are selected. Whether the approved one-opportunity-to-many-placement relationship is intended is an open question; the model permits it to support package sales.

### Placement

The sale/reservation joining an Organization, Advertiser, Campaign, Campaign Slot, optional source Opportunity, and assigned Salesperson.

Required attributes: identifier, organization, advertiser, campaign, campaign slot, assigned salesperson membership, status, sale price cents, currency, optional promoted location, campaign category, hold expiration when held, commission owner membership, timestamps, and cancellation metadata when canceled. The Phase D payment requirement is a separate immutable evidence record rather than a mutable Placement field.

Statuses: `Held`, `Reserved`, `Confirmed`, `Completed`, and `Canceled`.

Invariants:

- All references share the same organization.
- The slot belongs to the selected campaign.
- A Placement cannot exist until advertiser, campaign, and slot are selected.
- `Held` requires a future expiration timestamp.
- The authoritative payment requirement is exactly the full Placement sale price, in the Placement currency, with basis `full_sale_price`.
- `Confirmed` requires the requirement to be satisfied by net cleared allocations or one valid immutable full waiver. Confirmation occurs only through the controlled confirmation workflow.
- Controlled confirmation atomically changes the Placement from `Reserved` to `Confirmed`, its Slot from `Reserved` to `Sold`, and its Opportunity from `Reserved` to `Won`, and records immutable confirmation evidence.
- Only one active placement may occupy a slot.
- Canceled placements remain immutable history apart from append-only notes/audit events.
- Placement status, Invoice lifecycle/payment/aging states, Payment status, and Artwork status are separate dimensions.
- Sale price is copied onto the placement and does not change if the slot's standard price later changes.
- Reassigning the salesperson changes future responsibility, not historical commission ownership. Commission transfer is a separate Administrator-approved, reasoned, audited change.

## Artwork aggregate

### Artwork Package

The artwork workflow for exactly one Placement. It may reference assets or a prior package as its source, but approval is placement-specific.

Required attributes: identifier, organization, placement, advertiser, status, source package if reused, active proof version reference, approved proof version reference, timestamps.

Statuses: `Not Requested`, `Requested`, `Submitted`, `In Design`, `Proof Sent`, `Revision Requested`, `Approved`, and `Print Ready`.

### Artwork Version / Proof

An immutable versioned rendition in an Artwork Package.

Required attributes: identifier, organization, artwork package, positive sequential version number, file reference, submitted/created by, created timestamp, notes, and proof-sent timestamp when applicable.

Version number is unique within the package. Reusing artwork creates a version in the new placement's package that records its source; it does not reuse another placement's approval.

### Artwork Approval

An append-only approval of one proof version.

Required attributes: organization, artwork package, approved proof version, approver identity, approval timestamp, and approval notes. Replacing approved artwork requires a new version and a new approval; the former approval remains historical.

### Artwork Print-Ready Release

An immutable release of the current approved Artwork Version for one Placement. It links the Placement, Artwork Package, current Artwork Version, and exact approval decision. Production readiness additionally requires every current asset row to be well formed and its exact Storage object to exist with matching byte size and MIME type. A later version or any conflicting linkage makes the evidence unusable for release.

## Finance aggregate

### Placement Payment Requirement

One immutable organization-, advertiser-, campaign-, and Placement-scoped requirement equal to the Placement's full sale price and currency. Its sole basis is `full_sale_price`. Creation is controlled and idempotent by the Placement identity; a conflicting existing row fails closed.

### Payment Receipt and Clearance

A Payment Receipt is immutable positive-value evidence for one Advertiser and currency, with method, received time, optional reference, recorder, and optional organization-scoped operation ID. A separate immutable Clearance records when the receipt became cleared. Unclear receipts may be allocated but never count toward financial satisfaction. Receipt retries use exact operation identity; Clearance uses one-row exact reuse rather than an operation ID.

### Phase D Payment Allocation and Reversal

An immutable allocation assigns positive receipt value to one Placement Payment Requirement. Total allocations cannot exceed the receipt. An immutable reversal identifies one allocation, amount, type, effective time, reason, and recorder; cumulative reversals cannot exceed the allocation. Only reversals of cleared receipt allocations affect net cleared satisfaction. Allocation and reversal commands use organization-scoped operation IDs and exact replay.

### Placement Payment Waiver

One immutable full-requirement waiver, never a partial amount. Only Owner or Administrator may create it with a reason; Finance cannot waive. It satisfies the requirement without fabricating receipt, clearance, or allocation evidence and uses exact operation-ID replay.

### Placement Confirmation

Immutable evidence for the only accepted `Reserved -> Confirmed` mutation. It fixes the source and target Placement and Slot states, Campaign, Slot, operation ID, confirming membership, and timestamp. There is at most one confirmation per Placement and Slot and one operation identity per Organization.

### Invoice

A durable billing document belonging to an Organization, Advertiser, and Campaign. It is associated with one or more Placements through its line items. Version 1 invoices cannot span Campaigns.

Required attributes: identifier, organization, advertiser, campaign, invoice number, lifecycle, payment state, aging state, currency, issue date, due date, subtotal cents, adjustment/tax cents if applicable, total cents, allocated paid cents, balance cents, sent timestamp, and timestamps.

Invoice state has three independent dimensions:

- Lifecycle: `Draft`, `Sent`, `Void`.
- Payment state: `Unpaid`, `Partially Paid`, `Paid`, `Overpaid`, `Refunded`, `Partially Refunded`.
- Aging state: `Current`, `Overdue`.

Invoices are never hard-deleted.

### Invoice Line Item

An immutable-after-send charge description tied to one Campaign and one Placement.

Required attributes: identifier, invoice, organization, campaign, placement, description, quantity, unit amount cents, line total cents, and unpaid amount cents when cached. Every line's advertiser, campaign, and currency must match the invoice.

### Payment

A separate record of money received or attempted against an Invoice.

Required attributes: identifier, organization, advertiser, invoice, amount cents, currency, status, method, received/processed timestamp, external reference if any, and timestamps.

Statuses: `Pending`, `Succeeded`, `Failed`, `Refunded`, and `Partially Refunded`.

Payments are never hard-deleted. A successful payment may have many Refund records. Payment status summarizes its refund state without erasing the original success.

### Payment Allocation

An assignment of Payment value to one Invoice Line Item and therefore one Placement. Required attributes: identifier, organization, payment, invoice, invoice line item, placement, allocated amount cents, allocation method (`Proportional` or `Manual`), allocated by, reason for a manual change, and timestamp.

Successful payment value is allocated proportionally across unpaid invoice lines by default. Finance may change allocation while preserving adjustment history. Allocations cannot exceed available net payment value. For the implemented Phase D gate, only cleared allocations net of immutable reversals count toward the full-sale-price Placement Payment Requirement.

### Advertiser Credit

An organization- and advertiser-scoped unapplied credit balance created when successful payment value exceeds the Invoice balance. Required attributes: identifier, organization, advertiser, source payment, original amount cents, available amount cents, currency, status, created timestamp, and audit history.

Finance may apply credit to a future Invoice through traceable credit application records or refund it under refund approval rules. Credit is never automatically refunded and cannot cross advertisers, organizations, or currencies.

### Refund

An append-only return of funds against one successful Payment.

Required attributes: identifier, organization, payment, amount cents, status, reason, initiated by, created timestamp, and processed timestamp. Total successful refunds may not exceed the successful payment amount.

### Campaign Expense

An individual actual campaign cost. Required attributes include organization, campaign, expense category, description, actual amount cents, currency, incurred date, vendor/reference when available, status, created by, and timestamps. Campaign Expense is the authoritative ledger for actual campaign costs. A generic other-cost scalar is not authoritative and must not compete with this ledger.

### Campaign Production Release

Immutable evidence for exactly one controlled Campaign transition from `Proofing` to `Ready for Print`. Required attributes are organization, Campaign, organization-scoped operation ID, exact source and target statuses, release timestamp, and releasing membership. Only the dedicated atomic release RPC may create it. One release exists per Campaign and exact replay returns its historical result even after later forward progression or controlled cancellation.

While a released Campaign remains in `Ready for Print`, `Sent to Printer`, `Mailed or Published`, or `Completed`, Campaign Slot and Placement composition plus all artwork evidence are protected from meaningful mutation. New payment requirements and waivers are also blocked. A new allocation reversal is blocked exactly at `Ready for Print`; receipts, clearances, and allocations remain permitted. Release evidence survives cancellation.

### Campaign Production Package

Immutable parent evidence for the single printer-ready package derived from one Campaign Production Release. Required attributes are identifier, organization, Campaign, exact production-release identity, organization-scoped operation ID, fixed package and manifest versions, immutable manifest JSON and SHA-256 digest, package fingerprint SHA-256, exact aggregate asset count and byte total, creation timestamp, and creating membership. One package exists per production release; its first creation is allowed only while the Campaign is `Ready for Print`. Update and delete are prohibited.

The manifest is a historical snapshot rather than current display data. It contains Campaign print metadata, every structured production specification, production notes, release timestamp, deterministic slot order, advertiser name at package creation, and deterministic artwork entries. It excludes financial/payment evidence, customer contacts, internal evidence identifiers, and Storage locators. A later advertiser rename changes current display metadata but never rewrites the manifest.

### Campaign Production Package Asset

Immutable child evidence for one exact source Artwork Asset in a Campaign Production Package. Required attributes are organization, parent package, source Artwork Asset, exact Storage object identifier and version, deterministic slot and asset sequences, export-safe logical package path, and SHA-256 of the exact bytes. The child does not copy the raw Storage bucket or object path. Source linkage, package-local path, and sequence uniqueness prevent duplicate or ambiguous evidence. Parent and children remain private evidence tables with no browser or service-role table access.

### Campaign Printer Submission

Immutable evidence for the single manual printer handoff of one Campaign Production Package. Required attributes are identifier, organization, exact Campaign/release/package lineage, organization-scoped operation ID, fixed source `Ready for Print` and target `Sent to Printer`, submission timestamp, submitting membership, normalized submission method, normalized printer name, optional external reference, and request fingerprint SHA-256. Accepted methods are `email`, `printer_portal`, `secure_file_transfer`, and `other`. Exactly one submission exists per package and release; update, delete, replacement, and resubmission are prohibited.

The dedicated submission workflow inserts this evidence, performs the protected Campaign transition, and records one printer-submission audit atomically. Exact replay returns the historical record after forward progression or cancellation. Cancellation preserves the package, its assets, the submission, and their audits, while blocking new downloads and submission.

## Operations and history

### Task

An organization-scoped durable Human Task, distinct from derived operational attention. It has one creator, exactly one optional assignee, and at most one optional relation. The closed relation taxonomy is Campaign, Advertiser, Opportunity, Placement, Artwork Package, Payment Receipt, Production Package, Printer Submission, Client, Client Service, Service Obligation, and Service Obligation Occurrence.

Required attributes: identifier, organization, canonical title, optional canonical description, status, priority, optional assignee Membership, creator Membership, optional due timestamp, terminal timestamps, optional relation pair, origin, optional attention-lineage key, and created/updated timestamps.

Statuses are `Open`, `In Progress`, `Completed`, and `Canceled`; priorities are `Normal`, `High`, and `Urgent`; origins are `Manual`, `From Attention`, `Automation Handoff`, and `Service Occurrence`. Completed and Canceled are terminal and have exactly one matching terminal timestamp. Overdue is derived from an active Task's `due_at` at one statement-stable read instant and is not stored.

An attention-derived Task stores only an opaque stable lineage key. It is not a foreign key to ephemeral attention. One Organization may have at most one active Task for a given attention condition, while terminal history allows a later recurrence. Task events and command-operation evidence are immutable. History readers normalize all ten event types and never return raw event JSON or internal Membership, relation, operation, or event identifiers.

A `Service Occurrence` Task is created only by the dedicated deliberate handoff command. It always has an immutable Service Obligation Occurrence relation and a null attention key. At most one such Task is active per Organization/Occurrence; completing or canceling it permits a later deliberate handoff while the Occurrence remains Open. The Task and Occurrence lifecycles are independent: Task terminalization never satisfies or waives the Occurrence, and Occurrence terminalization never completes or cancels the Task. A Task never authorizes its relation; current service-domain authority is rechecked for reads and assignment.

### Operational attention and Task follow-up

Operational attention is an authenticated, role-projected read model recomputed from workflow facts. It is not durable state and is not a Task. The Operations Command Center displays it separately from durable Task Follow-Up.

Task Follow-Up returns one visible active Task when it is overdue, exactly Urgent, or assigned to an inactive Membership/Profile. Being unassigned or merely High priority does not qualify. Follow-up uses the same Task visibility and safe relation projection as the Task workspace, and it has no attention key or Task-creation semantics.

### Activity Event

An append-only chronological business timeline event, especially for an Advertiser. It records event type, organization, advertiser, actor, related entity, occurred timestamp, human-readable summary, and structured metadata.

Types include lead creation, call, email, note, reservation, invoice, payment, artwork submission, proof, approval, campaign completion, and renewal activity. Events may be system-generated or user-entered. Corrections append a new event rather than rewriting history.

### Audit Event

An append-only compliance/traceability record for important changes.

Required attributes: identifier, organization, actor User (or explicit system actor), entity type, entity identifier, action, previous value when appropriate, new value when appropriate, timestamp, and optional reason/correlation identifier.

Audit events cannot be edited or deleted through normal application use. Sensitive fields must be redacted according to a future retention policy.

## Relationship summary

```text
User ──< Organization Membership >── Organization
                                          │
                     ┌────────────────────┼────────────────────┐
                     ▼                    ▼                    ▼
                Advertiser            Campaign              Audit Event
                 │  │  │                 │  │
        Contact ─┘  │  └─ Location       │  └─ Campaign Slot
                    │                    │          │
                    ├─ Opportunity ──────┼────── Placement
                    │                    │          ├─ Artwork Package ─ Proof ─ Approval
                    │                    │          └─ Invoice Line Item
                    └─ Invoice ─ Invoice Line Item ─┘
                         └─ Payment ─ Refund
```

## Open questions requiring founder approval

1. Can one Opportunity intentionally produce multiple Placements, or must each placement have its own opportunity?
2. May an Advertiser have multiple categories, and which category controls exclusivity for a placement?
3. Should contact and location deletion be prohibited entirely or allowed only when never referenced?
4. Is tax required, and if so, which jurisdictions and rounding rules apply?
5. What membership assignment model determines which advertisers a Salesperson can access?
6. What retention and redaction rules apply to personal contact data and audit snapshots?
