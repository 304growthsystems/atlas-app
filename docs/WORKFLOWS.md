# Atlas Business Workflows

## Shared workflow requirements

Every command below runs within one active Organization Membership. The system must verify tenant scope and permission, validate the current record version/status, perform coupled state changes atomically, append required Activity Events and Audit Events, and return a stable result safe against accidental retry. “Notify” means create an in-product notification/task once such infrastructure exists; notification delivery is not specified here.

Approved policy decisions are recorded in [FOUNDER_DECISIONS.md](./FOUNDER_DECISIONS.md).

## 1. Create advertiser

**Actors:** Owner, Administrator, Sales Manager, Salesperson.

**Preconditions:** Actor has organization access; business name is supplied.

**Steps:**

1. Enter company name and optional website, category, phone, contacts, and locations.
2. Normalize name/domain/phone/address and search the organization for duplicates.
3. If candidates exist, choose an existing Advertiser or explicitly confirm a distinct business with reason.
4. Create the Advertiser, then contacts and locations in the same organization.
5. Set primary contact/location only to newly created or existing active children.
6. Append creation and duplicate-override events as applicable.

**Outcome:** One reusable Advertiser exists; campaign participation is added later through Opportunity/Placement.

**Failure:** Missing name, cross-tenant references, invalid primary record, or unacknowledged likely duplicate prevents creation.

## 2. Create campaign

**Actors:** Owner, Administrator; Sales Manager may create Draft campaigns if permitted by organization policy.

**Steps:**

1. Create a Draft with name, territory, product type, currency, dates, mailing quantity, costs, exclusivity setting, and intended slot count.
2. Validate non-negative cents/quantity and deadline order.
3. Record placement-area vocabulary appropriate to the product (front/back, section/page, etc.).
4. Save the Draft and append audit/activity events.
5. Do not enter Selling until required fields and inventory slots are valid.

**Outcome:** A Draft campaign ready for slot setup.

## 3. Add campaign slots

**Actors:** Owner, Administrator, Sales Manager.

**Preconditions:** Campaign is Draft; configured slot count has capacity.

**Steps:**

1. Enter unique position identifier, side/section, size, standard price cents, and notes per slot.
2. Validate campaign currency, non-negative price, uniqueness, and supported placement area.
3. Create each slot as Available unless explicitly initialized as House Ad or Unavailable with reason.
4. Reconcile actual slots with configured slot count.
5. Audit bulk and individual state changes.

**Outcome:** Campaign inventory is addressable and ready for Selling.

**Failure:** Duplicate identifiers or exceeding configured capacity fails without partial creation unless an explicit validated bulk operation reports per-row results.

## 4. Create opportunity

**Actors:** Owner, Administrator, Sales Manager, Salesperson.

**Steps:**

1. Select an existing Advertiser; create one through Workflow 1 if needed.
2. Assign an active Salesperson membership (self by default for Salesperson actors).
3. Optionally select Campaign, estimated value, follow-up date, and notes.
4. Create at New Lead, or at another authorized stage when prior activity is recorded.
5. Append lead activity to the advertiser timeline.

**Outcome:** A trackable sales opportunity with ownership and history.

## 5. Hold a slot

**Actors:** Owner, Administrator, Sales Manager, assigned Salesperson.

**Preconditions:** Advertiser and Campaign are selected; campaign permits sales; slot is Available; actor may manage the Opportunity/Advertiser.

**Steps:**

1. Select slot, Opportunity, salesperson, sale price, placement category, and expiration; default expiration is 72 hours after creation.
2. Atomically recheck slot availability and category exclusivity.
3. Create Placement as Held and set slot to Held.
4. Move Opportunity to Reserved only if product policy equates a hold with that stage; otherwise retain its stage (open question).
5. Schedule expiration handling and append reservation/hold timeline plus audit events. Sales Manager or Administrator may extend with reason/audit, but never beyond seven total days from original creation.

**Outcome:** Temporarily exclusive inventory with a visible expiration.

**Failure:** Concurrent occupancy, category conflict, expired/invalid deadline, or tenant mismatch creates no Placement.

## 6. Reserve a slot

**Actors:** Owner, Administrator, Sales Manager, assigned Salesperson.

**Preconditions:** Placement is Held and unexpired (or direct reservation is later approved); slot remains Held by that Placement.

**Steps:**

1. Revalidate occupancy, exclusivity, campaign status, and sale price.
2. If conflict exists, stop or collect an authorized override reason and audit it.
3. Change Placement to Reserved and slot to Reserved atomically.
4. Set Opportunity stage to Reserved.
5. Cancel scheduled hold expiry and append activity/audit events.

**Outcome:** Inventory is reserved without implying payment or artwork completion.

## 7. Send invoice

**Actors:** Owner, Administrator, Finance; Sales roles may request but not send unless later approved.

**Preconditions:** Invoice lifecycle is Draft with at least one valid line item; each Placement is active and belongs to the Invoice Organization, Advertiser, and Campaign; totals balance.

**Steps:**

1. Select one or more Placements from the same Organization, Advertiser, Campaign, and currency.
2. Create line items with frozen descriptions and amounts; calculate total in cents.
3. Assign organization-unique invoice number, issue date, and due date.
4. Review recipient billing contact and delivery destination.
5. Change lifecycle from Draft to Sent, retain independent Payment state and Aging state, and record sent timestamp/delivery details.
6. Append invoice timeline and audit events.

**Outcome:** Durable Sent Invoice with balance equal to total less successful net payments.

**Failure:** Empty invoice, mismatched advertiser/currency/tenant, invalid totals, or already-sent mutation fails. Corrections require approved adjustment/void policy.

## 8. Record and apply Phase D financial evidence

**Actors:** Owner, Administrator, Finance; automated payment integration in the future acts as System.

**Preconditions:** The Advertiser and Placement relationships are tenant-consistent. The receipt amount is positive and uses a valid currency. A Placement payment requirement, when created, must equal the full authoritative sale price.

**Steps:**

1. Owner, Administrator, or Finance ensures the Placement has one immutable requirement equal to its full sale price; exact repeat returns the existing row and a conflict fails closed.
2. Record an immutable positive receipt with an organization-scoped operation ID, method, received time, currency, and optional reference.
3. Record a separate immutable clearance only after the receipt has cleared. Allocation before clearance is permitted but contributes zero to satisfaction.
4. Allocate positive receipt value to a same-advertiser, same-currency Placement requirement with an operation ID; all allocations across the receipt must remain within its gross value.
5. If money is refunded, disputed, or charged back, append a reversal with an operation ID, positive amount, effective time, and reason. Cumulative reversals cannot exceed the allocation.
6. Compute financial satisfaction only from cleared allocated value minus reversals. Owner or Administrator may instead create one immutable full-requirement waiver with a reason; Finance cannot waive.
7. Keep receipt, clearance, allocation, reversal, and waiver evidence immutable and emit only the applicable first-success audit event.

**Outcome:** Financial evidence remains append-only, exact, and independently reconcilable. No receipt, clearance, allocation, or browser calculation changes Placement status by itself.

**Failure:** Allocation or tenant/campaign mismatch fails atomically. Excess is never silently discarded or automatically refunded.

## 9. Confirm placement

**Actors:** Owner, Administrator, Sales Manager, or the Salesperson assigned to the Placement or its Opportunity.

**Preconditions:** Campaign is Selling, Artwork Collection, or Proofing; Placement and Slot are both Reserved; Opportunity is Reserved; assignment, occupancy, advertiser, category, and tenant relationships are consistent; and the full-sale-price requirement is satisfied by cleared allocations net of reversals or one valid full waiver.

**Steps:**

1. Generate an organization-scoped confirmation operation ID and call only `confirm_reserved_placement`.
2. Lock and revalidate Campaign, Slot, Placement, Opportunity, and the complete financial evidence graph.
3. Reject an unassigned Salesperson and every unsupported role; reject missing, unsatisfied, or conflicting financial evidence.
4. Record immutable confirmation evidence, atomically change Placement `Reserved -> Confirmed` and Slot `Reserved -> Sold`, and change Opportunity `Reserved -> Won`.
5. Append one `placement.confirmed` audit event on first success.
6. On exact retry, return the recorded historical result without another mutation or audit event. A reused operation ID for another Placement conflicts.

**Outcome:** Sold inventory with immutable confirmation evidence. Artwork remains a separate later gate; payment satisfaction was mandatory for confirmation.

## 10. Request artwork

**Actors:** Owner, Administrator, Designer; Sales roles may initiate for their assigned placements if policy permits.

**Preconditions:** Placement is Reserved or Confirmed; Artwork Package exists and is Not Requested or Revision Requested as appropriate.

**Steps:**

1. Choose recipient contact, required assets, instructions, and due date.
2. Record request and delivery attempt.
3. Set package to Requested.
4. Create follow-up Task and timeline/audit events.

**Outcome:** A placement-specific, deadline-tracked artwork request.

## 11. Submit artwork

**Actors:** Advertiser for its own placement; Designer, Administrator, or authorized Sales role on advertiser's behalf.

**Steps:**

1. Upload/reference allowed files and add submission notes.
2. Virus/type/size validation is required by future file-storage design.
3. Create an immutable next Artwork Version with submitter and source metadata.
4. Set status to Submitted; complete/update related collection Task.
5. Append submission timeline and audit events.

**Outcome:** Versioned source material is available for design/proofing.

## 12. Send proof

**Actors:** Designer, Administrator, Owner.

**Preconditions:** Package is Submitted, In Design, or Revision Requested; a new immutable proof version exists.

**Steps:**

1. Select the exact version, recipient contact, and message.
2. Record delivery attempt and sent timestamp against that version.
3. Set active proof version and package status to Proof Sent.
4. Create approval follow-up Task due by proof deadline.
5. Append proof timeline and audit events.

**Outcome:** The recipient can approve or request revision of a named version.

## 13. Request revision

**Actors:** Advertiser for its own proof; Designer, Administrator, Owner; authorized Sales role on behalf of advertiser with attribution.

**Preconditions:** Exact proof is Proof Sent or currently Approved.

**Steps:**

1. Record requested changes, requester identity, and timestamp against the version.
2. If previously approved/print-ready, retain approval history but invalidate it for future production.
3. Set package to Revision Requested and create/assign design Task.
4. Append timeline and audit events.

**Outcome:** Current proof is not production-ready; next proof must receive a new version number.

## 14. Approve proof

**Actors:** Authorized Advertiser contact for its own proof, Owner, or Administrator. Designer may not approve.

**Preconditions:** Package is Proof Sent; selected version is current and immutable.

**Steps:**

1. Display exact proof version and collect approval notes/affirmation.
2. Record approver identity, timestamp, notes, and approved version in an append-only Artwork Approval.
3. Set package to Approved.
4. Complete approval Task and append timeline/audit events.
5. A Designer later verifies production requirements and changes Approved to Print Ready.

**Outcome:** Verifiable approval exists for a specific version.

## 15. Mark campaign ready for print

**Actors:** Owner, Administrator, Designer.

**Preconditions:** Campaign is Proofing and the authoritative readiness predicate returns exactly one internally consistent ready result: valid Campaign data and positive mailing quantity; 1-500 exact configured slots; every Slot Sold with exactly one Confirmed Placement; no House Ads or category/relationship conflicts; current print-ready release evidence with exact Storage integrity for every Placement; and every full-sale-price payment requirement satisfied or validly fully waived with no evidence conflicts.

**Steps:**

1. Display the read-only advisory readiness model. Designer and Sales Manager receive only coarse financial readiness; the UI exposes no financial amounts or evidence identifiers.
2. An eligible Owner, Administrator, or Designer starts one operation-ID attempt through the dedicated release form.
3. `release_campaign_to_ready_for_print` locks the Campaign and complete composition, Opportunity, artwork, financial, and exact Storage evidence graph and recalculates readiness inside the transaction.
4. If ready, insert one immutable Campaign Production Release, change Campaign exactly `Proofing -> Ready for Print`, and append one `campaign.production_released` audit event atomically.
5. Return the immutable result on exact retry. A changed Campaign identity for the operation conflicts; a different operation after release is rejected as already released.

**Outcome:** A reproducible production set is ready for printer submission, backed by immutable release evidence. The generic campaign transition remains incapable of this edge.

## 16. Create and securely download the production package

**Actors:** Owner, Administrator, Designer.

**Preconditions:** Campaign is exactly Ready for Print, has one valid immutable Phase D production release, has no existing production package, and the released source artwork and private Storage evidence still match.

**Steps:**

1. The operator supplies all structured manufacturing specifications and optional printer-facing notes. The browser creates an operation UUID only for the first valid submission and keeps it outside the DOM.
2. Trusted server orchestration derives Organization and actor from selected authenticated context, obtains the released source graph, downloads each exact private Storage object, and verifies its MIME type, byte count, object identity/version, and SHA-256.
3. The finalizer locks the Campaign first, locks the remaining source graph in deterministic class/identity order, and revalidates the graph, advertiser-name snapshot, Storage evidence, deterministic manifest, manifest digest, ordered package fingerprint, and aggregate count/bytes.
4. First success atomically inserts one immutable package parent, the exact ordered child evidence, and one `campaign.production_package_created` audit. Same-state exact replay re-downloads and rehashes the current source graph, compares the full ordered preflight payload, and returns without reinserting or auditing; changed preflight evidence conflicts. Replay after later lifecycle progression remains a historical no-download read.
5. The authenticated package read is hash-free and returns structured specifications plus a current integrity result. Authorized downloads use only Campaign ID and deterministic slot/asset sequences; service-only resolvers return the full manifest or exact asset evidence immediately before integrity verification. The manifest route verifies the authoritative digest before returning a hash-free download projection. No signed URL or browser-supplied Storage path is used.

**Outcome:** The Campaign remains Ready for Print with one immutable, integrity-verifiable production package. Manifest and individual asset downloads are available; ZIP export is deferred.

## 17. Submit campaign to printer

**Actors:** Owner, Administrator, Designer.

**Preconditions:** Campaign is exactly Ready for Print and has one valid immutable production release and its one immutable production package.

**Steps:**

1. Enter a normalized printer name, choose exactly `email`, `printer_portal`, `secure_file_transfer`, or `other`, and optionally enter a non-sensitive external reference.
2. The browser creates an independent operation UUID only for the first valid submission and keeps it outside the DOM. Trusted context supplies Organization, actor, role, and submitting membership.
3. `submit_campaign_to_printer` locks the Campaign first, validates exact release/package lineage and the one-submission invariant, and fingerprints the normalized request. Before first evidence insertion, the package gate locks current Storage rows and revalidates exact child count/bytes, current print-ready Artwork version/release, manifest-child fields, and Storage identity/version/MIME/bytes.
4. First success atomically inserts immutable submission evidence, changes exactly `Ready for Print -> Sent to Printer`, and appends one `campaign.printer_submitted` audit. It creates no generic status-change audit.
5. Exact retry returns the historical submission without another transition, evidence row, or audit. The generic transition RPC and direct Campaign update cannot perform this edge.

**Outcome:** The Campaign is Sent to Printer through the sole application-semantic mutation path, retains secure package downloads, and presents immutable safe submission evidence to authorized operators. Stale package evidence creates no submission, Campaign transition, or audit.
Command Center presents that stale state as a non-actionable production-review blocker rather than a printer-submission action.

## 18. Mark mailed or published

**Actors:** Owner, Administrator.

**Preconditions:** Campaign is Sent to Printer; mailing/publication occurred.

**Steps:**

1. Record actual date/time, quantity if known, confirmation source, and evidence/reference.
2. Resolve or annotate differences from scheduled date/quantity.
3. Change status to Mailed or Published.
4. Append campaign and advertiser timeline events plus audit event.

**Outcome:** Delivery/publication is evidenced, not inferred from scheduled date.

## 19. Complete campaign

**Actors:** Owner, Administrator.

**Preconditions:** Campaign is Mailed or Published; closeout checklist is complete. Open invoices may remain, but must be surfaced.

**Steps:**

1. Review delivery evidence, active placement statuses, financial balances, and unresolved Tasks.
2. Change Confirmed placements to Completed where fulfillment occurred.
3. Change Campaign to Completed.
4. Preserve outstanding collections as finance work; do not mark invoices paid.
5. Append completion activity/audit events and identify renewal candidates.

**Outcome:** Operations are closed while finance history and balances remain active.

## 20. Create renewal opportunity

**Actors:** Owner, Administrator, Sales Manager, assigned Salesperson; System may suggest.

**Preconditions:** Advertiser has a prior Placement or Opportunity and remains active.

**Steps:**

1. Select source Placement/Opportunity and target campaign if known.
2. Copy only appropriate sales context; do not copy status, payment, or approval.
3. Assign salesperson using current assignment policy.
4. Create a new Opportunity at Renewal Due with follow-up date.
5. Link source record and append renewal activity/audit events.

**Outcome:** Renewal is a new trackable sale without rewriting the original history.

## 21. Cancel reservation and release inventory

**Actors:** Owner, Administrator, Sales Manager; assigned Salesperson for Held/Reserved if policy permits.

**Preconditions:** Placement is Held or Reserved and owns the corresponding Held/Reserved slot.

**Steps:**

1. Collect cancellation reason and effective timestamp.
2. Review related Invoice, Payment, Artwork Package, Tasks, and exclusivity override.
3. Atomically set Placement to Canceled and slot to Available, unless an authorized user selects House Ad or Unavailable with a separate reason.
4. Cancel related open operational Tasks; do not delete them.
5. Do not automatically delete/void invoices or refund payments; start the applicable finance workflow.
6. Update Opportunity to Follow-Up or Lost with reason, as selected.
7. Append cancellation/release timeline and audit events.

**Outcome:** Inventory is sellable again and the canceled reservation remains historical.

## 22. Review the Operations Command Center

**Actors:** authenticated active internal roles; Advertiser is denied.

1. Resolve the current active Organization, Profile, Membership, and role from trusted session context.
2. Load derived Workflow Attention once, the role-safe Operational Summary once, and durable Task Follow-Up once. Use bounded Campaign-name and member projections; do not issue per-row queries.
3. Present Workflow Attention and Task Follow-Up as distinct sections and counts. Campaigns Affected is based only on Workflow Attention; Operational Summary is based only on its dedicated summary read model.
4. Permit deliberate attention-to-Task creation only from F1 rows. Task Follow-Up may complete or reassign a Task but never creates another Task.
5. Describe an empty attention projection only as no current authoritative items for this actor. Do not claim Atlas automated, handled, or resolved absent work.

## 23. Create and operate a Human Task

**Actors:** active internal members within their domain and assignment authority.

1. For manual creation, select an optional relation through the bounded domain-specific selector and an optional assignee through the bounded active-member projection. For attention conversion, submit only the opaque attention key and re-resolve the current visible condition inside the command.
2. Generate an operation UUID only after local validation and deliberate submission. Hold it outside the DOM and reuse it after ambiguous, thrown, or malformed results; lock same-tick duplicates.
3. The command resolves trusted actor context, validates relation and assignee authority, takes the accepted operation/Task/domain locks, and rejects terminal or stale state.
4. First success mutates one Task and atomically appends one immutable normalized event plus one immutable operation-evidence row. Exact retry returns the stored result; changed reuse conflicts; failure leaves the operation ID reusable.
5. Supported commands are create, create from attention, create from a Service Occurrence, start, return to Open, complete, cancel, assign/unassign, change due date, change priority, edit title/description, and change/clear a generic relation. There is no reopen command, and an occurrence-handoff relation is immutable.
6. Read Task history through the normalized history projection. Never render raw event JSON, UUID fallback labels, source-attention keys, operation IDs, evidence identifiers, Storage paths, hashes, SQLSTATE, or raw database payloads.
7. Derive follow-up separately: active Tasks qualify only when overdue, Urgent, or assigned to an inactive Membership/Profile. One Task appears once even when several conditions apply.

## 24. Create and operate a Client Service engagement

**Actors:** Owner or Administrator for delivery ownership and lifecycle; Sales Manager additionally for Draft creation.

1. Select an Active Client and Active Service Definition, generate a caller-held operation UUID, and create a Draft. The command accepts no owner, status, price, configuration, or date and creates no obligation or Task.
2. An Owner or Administrator separately assigns an active same-Organization Owner/Administrator Membership backed by an active Profile. A Draft may be unassigned; Active/Paused may change only to another non-null eligible owner.
3. Activate only from Draft after re-locking and revalidating the Active Client, Active definition, eligible owner, and Organization timezone. Capture one statement instant and set `started_on` to its Organization-local date.
4. Pause only Active to Paused. Resume only Paused to Active after revalidating Client, definition, and owner. Both preserve the original start date and owner and create no second service-period row.
5. End Draft, Active, or Paused to terminal Ended. Derive `ended_on` from the same authoritative timezone rule. End remains available when Client, definition, or owner state has drifted so invalid history can be closed without reopening it.
6. First success appends exactly one immutable `created`, `owner_changed`, `activated`, `paused`, `resumed`, or `ended` event and one operation-evidence record. Exact retry returns the snapshot; changed reuse conflicts; failure leaves the UUID reusable.
7. Before Client archive, take the same Client serialization lock and reject while any Draft, Active, or Paused Client Service exists. Never end services automatically. Catalog retirement also never cascades; it blocks later activation/resume but not end.

## 25. Define and govern a Service Obligation

**Outcome:** A deterministic delivery schedule exists under a Client Service without creating occurrences, completion evidence, assignments, or Tasks.

1. Owner, Administrator, or Sales Manager supplies a canonical operation UUID, parent Client Service, stable code, title, optional description, schedule type, and anchor business date. The controlled command creates exactly one Draft, one `created` event, and replay evidence.
2. While Draft, the same roles may update title, description, schedule type, and anchor. One successful update creates one event; a schedule-changing update uses `schedule_updated` and records the prior/new details and schedule explicitly.
3. Owner or Administrator may activate only when the Client and parent Client Service are Active and the Organization timezone is valid. Activation creates no occurrence or Task.
4. After activation, only title and description may change. To alter recurrence, retire the Obligation and create a replacement with a new code.
5. Owner or Administrator may retire Draft or Active. Retired is terminal and never changes the parent Client Service.
6. A Draft or Paused parent may retain Draft definitions but cannot activate them. A Paused parent retains existing Active Obligations. An Ended parent blocks create/activate but permits retirement cleanup. No state cascades automatically.
7. Definition reads calculate recurring `next_due_on` from one Organization-local statement date. Monthly dates always derive from the original anchor day and clamp to month end, so February clamping cannot drift later months. Occurrence reads separately carry authoritative due and resolution state.

## 26. Materialize and resolve due Service Obligation Occurrences

**Outcome:** Eligible scheduled commitments at or before Organization-local today become durable occurrence evidence without creating assignments, Tasks, attention, or external-delivery claims.

1. Owner or Administrator submits an Obligation ID, canonical operation UUID, and limit from 1 through 200. No date or future horizon comes from the browser.
2. The database captures statement time once, validates the Organization timezone and lineage, locks the Client/Client Service/Obligation in lifecycle order, and derives dates through the G3A helpers.
3. Lifecycle events prove day eligibility. Dates before Obligation activation and wholly paused Client Service days are skipped permanently; any non-zero same-day active overlap remains eligible. Previously missed eligible dates can be recovered after pause, end, or retirement.
4. Missing eligible dates are inserted oldest-first with unique Organization/Obligation/date identity. At most the requested limit is created, `has_more` says whether another eligible missing date exists, and no future row is persisted.
5. Exact operation replay returns the exact stored created IDs/count/`has_more`; changed reuse conflicts and failed commands consume no operation evidence.
6. Owner or Administrator may manually satisfy an Open occurrence with a required canonical completion summary, producing exactly one `manual_completion` attestation, or waive it with a required reason, producing exactly one `waiver` evidence row.
7. Satisfied and Waived are terminal. Parent pause/end or Obligation retirement leaves existing Open occurrences untouched. Overdue is read-time state for Open dates before Organization-local today.
8. Sales Manager may read authorized occurrences without resolving them. An account-owning Salesperson may read visible identity/status with the resolution summary removed. Finance, Designer, and external actors have no generic G3B read.

## 27. Deliberately hand off an open Service Occurrence

**Outcome:** Owner or Administrator creates durable human work for one authoritative open Occurrence without changing occurrence evidence or granting service-domain access.

1. Submit only the Occurrence ID, caller-held operation UUID, canonical title/optional description, explicit priority, optional explicit due instant, and optional assignee. Do not submit origin, relation type, attention key, Client/Service/Obligation lineage, actor, role, or Organization authority.
2. The database resolves trusted context and complete Occurrence lineage, locks the Occurrence, requires Open status, and rejects any existing active occurrence-derived Task. It never derives priority from overdue, copies `scheduled_on` to `due_at`, or infers an assignee.
3. Only Owner/Administrator may create the handoff. The optional target must be an active same-Organization Owner/Administrator Membership backed by an active Profile. Sales Manager may retain independent G3B visibility but has no handoff creation or assignment authority.
4. First success creates one `service_occurrence` Task, one `created` Task event, and one `create_from_service_occurrence` operation record. Exact replay returns the stored result; changed reuse conflicts; a different operation attempting a second active handoff returns the stable active-handoff error.
5. Completing or canceling the Task leaves the Occurrence unchanged. Satisfying or waiving the Occurrence leaves the Task unchanged. If the Task is terminal while the Occurrence remains Open, a later deliberate handoff may be created.
6. Generic relation selectors expose Client, Client Service, and Service Obligation only. Occurrences have no generic selector, no automatic Task creation, and no service-attention projection in G3C.

## Edge-case operating behavior

Campaign cancellation is a separate destructive workflow rather than a status shortcut. It requires confirmation and a preserved reason, rejects a repeated request after the campaign becomes terminal, and atomically audits every canceled placement, lost opportunity, and slot actually released. Owner and Administrator may cancel a production Campaign; Sales Manager remains limited to Draft, Selling, and Artwork Collection. Cancellation after package creation preserves the release, package, package assets, and package audit, while blocking new downloads and submission. Cancellation after submission also preserves the immutable submission and printer audit. Exact package/submission replay remains historical, and no reopen workflow exists. An already-authorized in-flight asset download may finish if cancellation commits afterward.

After a successful release, Slot/Placement composition and artwork evidence are immutable through the protected forward production states. New payment requirements and waivers are blocked. New reversals are blocked exactly at Ready for Print, while receipts, clearances, and allocations remain allowed. Reversal policy beyond Ready for Print remains future work. The only controlled forward production path is `Proofing -> release -> Ready for Print -> package creation -> manifest/assets -> printer submission -> Sent to Printer -> Mailed or Published -> Completed`, with Owner/Administrator cancellation branches before completion.

| Edge case | Required behavior |
|---|---|
| Hold expiration | Idempotently cancel only a still-Held placement; release its slot; retain history |
| Duplicate advertiser | Block silent duplicate; reuse existing or capture authorized distinct-business rationale |
| Partial payment | Separate Payment; recompute balance; set Payment state and Aging state independently |
| Overpayment | Fully pay Invoice and create exact excess as unapplied Advertiser Credit; Finance later applies or refunds it |
| Refund | Append Refund against original successful Payment; never rewrite/remove receipt |
| Canceled campaign | Preserve all history; release eligible inventory; separately resolve invoices/refunds |
| Canceled placement | Preserve record and related history; release slot when eligible |
| Reassigned salesperson | Change future responsibility; retain historical commission ownership unless Administrator approves an audited transfer |
| Reused artwork | Create new package/version source link; require placement-specific approval |
| Revised approved proof | New version; old approval remains historical but is not current; reapprove |
| Conflicting categories | Active Holds block competitors; same Advertiser may buy multiple slots; otherwise block or require authorized audited override |
| Missed deadlines | Derived health warning and urgent task/escalation; do not silently change campaign status |
| Slot made unavailable | Require no active placement, or move/cancel it first; record reason/audit |
| House ad | No advertiser placement/revenue; exclude or separately report in inventory metrics |
| Multiple locations | One Advertiser with many Locations; placement optionally chooses promoted location |
| Multiple slots | Separate Placement per slot; enforce exclusivity and price/artwork independently |
| One invoice, multiple placements | Separate line per placement; same advertiser/currency; preserve allocation traceability |

## Open questions requiring founder approval

1. Does a hold move an Opportunity to Reserved, or only a formal reservation?
2. Are invoice line amounts editable after Sent, or must correction use void/reissue or credit adjustments?
3. May campaigns complete with unresolved tasks or outstanding invoices, and which items are blockers versus warnings?
4. What is the precise closeout checklist and renewal timing?
5. How are proportional-allocation rounding remainders assigned?
6. What evidence is required when Owner/Administrator records proof approval received outside the portal?
