# Atlas Roles and Permissions

## Authorization model

Authorization is evaluated for an active Organization Membership, not for a User globally. A user with different roles in different organizations receives only the current organization's role. No role bypasses organization isolation.

Approved policy decisions are recorded in [FOUNDER_DECISIONS.md](./FOUNDER_DECISIONS.md).

Permissions use three scopes:

- **All:** all records in the current organization.
- **Assigned:** records assigned to the member plus the minimum related records needed to perform the work.
- **Own advertiser:** only records belonging to advertiser account(s) explicitly linked to an Advertiser membership.

Role checks must be enforced on the server for every command and query. Hiding interface controls is not authorization. Sensitive exports, attachments, reports, search results, audit values, and timeline events follow the same scope.

Legend:

- `✓` permitted within the role's scope.
- `V` view only within scope.
- `L` limited operation described in Notes.
- `—` not permitted.

## Role definitions

### Owner

Full organization access, including membership/role management, ownership transfer, billing-plan settings, organization-wide configuration, and destructive organization actions. At least one active Owner must remain.

### Administrator

Broad operational access. Cannot transfer ownership, remove/demote the last Owner, change billing plan, delete/close the Organization, or perform other ownership-only actions.

### Sales Manager

Organization-wide sales access: sales team visibility, Advertisers, Opportunities, Placements, related Tasks, campaign inventory needed for selling, and sales reporting. No financial transaction authority unless separately granted by a future permission system.

### Salesperson

Assigned-scope access to Advertisers, Opportunities, Placements, Tasks, relevant campaign inventory, and commission-related data. Assignment must be explicit; general organization-wide customer or financial access is prohibited.

### Designer

Artwork/proof/approval workflow access and only the Advertiser contact/location/campaign/placement data required to execute that work. No broad sales notes or financial details.

### Finance

Invoices, Payments, Refunds, financial reporting, Advertiser billing contacts, and related campaign/placement context. No sales-team administration or artwork modification.

### Advertiser

Portal-only access to Advertisers granted through separate active Advertiser Portal Memberships. A user may represent multiple Advertisers but must select an explicit Advertiser context; every query and command is constrained to that context. It cannot see internal notes, margin/cost data, unselected or ungranted advertisers, other slots' buyers, internal audit records, or staff-only reports.

## Organization and membership permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View organization profile | ✓ | ✓ | V | V | V | V | V | Expose only fields needed by role |
| Edit operational organization settings | ✓ | ✓ | — | — | — | — | — | Includes product configuration, not billing plan |
| View members | ✓ | ✓ | L | — | L | L | — | Manager sees sales team; Designer/Finance see staff identity needed for attribution |
| Invite/remove non-Owner members | ✓ | ✓ | — | — | — | — | — | Removal cannot violate record/audit history |
| Assign/change roles | ✓ | L | — | — | — | — | — | Administrator cannot grant Owner or change Owners |
| Transfer ownership | ✓ | — | — | — | — | — | — | Must retain active Owner and audit transfer |
| Change billing plan | ✓ | — | — | — | — | — | — | Ownership-only |
| Close/delete organization | ✓ | — | — | — | — | — | — | Exact destructive policy remains undefined |
| View audit log | ✓ | ✓ | L | — | — | L | — | Manager: sales events; Finance: financial events only |

## Advertiser, contact, and location permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| List/view Advertisers | ✓ | ✓ | ✓ | Assigned | L | L | Own | Designer gets production contacts; Finance gets billing contacts |
| Create Advertiser | ✓ | ✓ | ✓ | ✓ | — | — | — | Duplicate review required |
| Edit core Advertiser details | ✓ | ✓ | ✓ | Assigned | — | L | L | Finance: billing fields; Advertiser: approved portal fields only |
| Archive Advertiser | ✓ | ✓ | L | — | — | — | — | Sales Manager only when no blocking active records |
| Manage Contacts/Locations | ✓ | ✓ | ✓ | Assigned | L | L | L | Limited roles only fields relevant to their function |
| Set primary Contact/Location | ✓ | ✓ | ✓ | Assigned | — | L | L | Finance may set billing contact only if modeled separately |
| View advertiser timeline | ✓ | ✓ | ✓ | Assigned | L | L | L | Each limited role sees only permitted event types/fields |
| Add calls/emails/sales notes | ✓ | ✓ | ✓ | Assigned | — | — | — | Internal notes hidden from Advertiser |
| View another advertiser | ✓ | ✓ | ✓ | Only if assigned | Only if work requires | Only if billing requires | — | Cross-advertiser leakage prohibited |

## Service catalog permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View Draft definitions | Yes | Yes | Yes | No | No | No | No | Product planning is internal to catalog managers |
| View Active definitions | Yes | Yes | Yes | View | View | View | No | Active catalog identity only; no Client enrollment data |
| View Retired definitions | Yes | Yes | Yes | No | No | View | No | Finance receives historical identity without Draft planning |
| Create Draft definition | Yes | Yes | Yes | No | No | No | No | Code is immutable and Organization-unique |
| Edit Draft details | Yes | Yes | Yes | No | No | No | No | Name and optional description only |
| Edit Active details | Yes | Yes | No | No | No | No | No | Code and status are not editable through this command |
| Activate Draft definition | Yes | Yes | No | No | No | No | No | Dedicated idempotent command |
| Retire Draft/Active definition | Yes | Yes | No | No | No | No | No | Retired is terminal; no delete or restore |

Service catalog access never implies a Client receives a service. That relationship is represented separately by Client Service. The catalog UI exposes only the accepted role projection and still contains no pricing, billing, obligations, or delivery cadence.

## Client Service permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View Draft engagements | Yes | Yes | Yes | No | No | No | No | Draft preparation is hidden from downstream roles |
| View Active/Paused/Ended | Yes | Yes | Yes | Assigned Client only | No | Yes | No | Salesperson assignment is the Client primary account owner only |
| Create Draft engagement | Yes | Yes | Yes | No | No | No | No | Requires Active Client and Active definition; accepts no owner/date |
| Assign/change delivery owner | Yes | Yes | No | No | No | No | No | Eligible target roles are Owner/Administrator only |
| Unassign delivery owner | Draft only | Draft only | No | No | No | No | No | Active/Paused must retain an owner |
| Activate/Pause/Resume/End | Yes | Yes | No | No | No | No | No | Resume revalidates Active Client/definition and eligible owner |
| View delivery-owner options | Yes | Yes | No | No | No | No | No | Display name and role only; no email or user/Profile identifier |

Client Service delivery ownership is separate from Client account ownership and Human Task assignment. Retired definitions do not cascade. A non-ended engagement blocks Client archive. The Client workspace exposes the accepted engagement controls, while price and billing remain absent and occurrence, delivery evidence, and operational attention remain authoritative downstream Service Operations concerns. Scheduled commitments live in the separate Service Obligation domain. G3C permits it only as a generic Task relation.

## Service Obligation permissions

| Capability | Owner | Administrator | Sales Manager | Salesperson | Finance | Designer | Advertiser |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Read all lifecycle states for readable Client Services | Yes | Yes | Yes | No | No | No | No |
| Read Active identity for an account-owned Client | Yes | Yes | Yes | Yes | No | No | No |
| Create Draft under Draft/Active/Paused parent | Yes | Yes | Yes | No | No | No | No |
| Edit Draft details/schedule | Yes | Yes | Yes | No | No | No | No |
| Edit Active title/description | Yes | Yes | No | No | No | No | No |
| Activate under an Active parent | Yes | Yes | No | No | No | No | No |
| Retire Draft/Active | Yes | Yes | No | No | No | No | No |

No role receives direct table access. Capabilities are derived by the read RPC; Server Actions accept no actor, role, Organization, owner, or assignee authority from the browser. Service Obligations have no direct assignee. Finance and Designer receive no generic G3A projection; later occurrence/work projections must establish their own minimum authority.

## Service Obligation Occurrence permissions

| Capability | Owner | Administrator | Sales Manager | Finance | Designer | Salesperson | Advertiser/external |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Materialize due occurrences | Yes | Yes | No | No | No | No | No |
| Read authorized occurrences | All | All | Client Services visible under G2 | No | No | Primary-account-owned Client, Active visible Obligation only | No |
| See resolution summary | Yes | Yes | Yes | No | No | No (coarsened to null) | No |
| Manually satisfy open occurrence | Yes | Yes | No | No | No | No | No |
| Waive open occurrence | Yes | Yes | No | No | No | No | No |

Occurrence permissions are resolved in controlled RPCs from trusted Organization/Profile/Membership context. Tables have RLS with zero policies and no direct `PUBLIC`, `anon`, `authenticated`, or `service_role` privileges. Occurrences carry no assignee. G3C permits a separate deliberate Owner/Administrator-created Human Task handoff; it does not broaden occurrence resolution authority.

## Campaign and inventory permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| List/view Campaigns | ✓ | ✓ | ✓ | V | V | V | L | Advertiser sees only campaigns containing its records |
| Create/edit Draft Campaign | ✓ | ✓ | L | — | — | L | Manager may create; Finance edits cost fields only |
| Configure dates/product/territory | ✓ | ✓ | ✓ | — | V | — | — | Changes near deadlines audited |
| Configure campaign costs | ✓ | ✓ | V | — | — | ✓ | — | Sales may see only price/margin data permitted by policy |
| Add/edit Available slots | ✓ | ✓ | ✓ | — | V | V | — | Occupied slot changes restricted |
| Mark slot Unavailable/House Ad | ✓ | ✓ | ✓ | — | — | — | — | Reason and audit required |
| View slot occupancy | ✓ | ✓ | ✓ | V | V | V | L | Advertiser sees only own placement, not competitor identity |
| Enable category exclusivity | ✓ | ✓ | ✓ | — | V | — | — | Campaign configuration change audited |
| Override category conflict | ✓ | ✓ | L | — | — | — | — | Sales Manager permission requires founder approval |
| Advance sales-stage campaign statuses | ✓ | ✓ | ✓ | — | V | V | — | Draft through Proofing, subject to gates |
| Release to Ready for Print | ✓ | ✓ | — | — | ✓ | — | — | Dedicated atomic release RPC only; generic transition denied |
| Mark Sent to Printer | ✓ | ✓ | — | — | ✓ | — | — | Dedicated atomic submission RPC and immutable package required; generic transition denied |
| Mark Mailed/Published | ✓ | ✓ | — | — | — | — | — | Must record evidence |
| Complete Campaign | ✓ | ✓ | — | — | — | V | — | Closeout gate required |
| Cancel Campaign | ✓ | ✓ | L | — | — | — | — | Manager only in Draft/Selling/Artwork Collection; Owner/Admin in any nonterminal state |

## Opportunity and placement permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View Opportunities | ✓ | ✓ | ✓ | Assigned | — | — | — | Internal pipeline hidden from Advertiser |
| Create/update Opportunity | ✓ | ✓ | ✓ | Assigned | — | — | — | Stage and assignment rules apply |
| Assign/reassign Salesperson | ✓ | ✓ | ✓ | — | — | — | — | Changes future responsibility only |
| Transfer commission ownership | ✓ | ✓ | — | — | — | — | — | Administrator approval, reason, and audit required |
| Mark Opportunity Won/Lost | ✓ | ✓ | ✓ | Assigned | — | — | — | Won requires placement; Lost requires reason |
| Create renewal Opportunity | ✓ | ✓ | ✓ | Assigned | — | — | — | System may suggest but not finalize |
| View Placements | ✓ | ✓ | ✓ | Assigned | L | L | Own | Limited roles see function-required fields |
| Hold/Reserve slot | ✓ | ✓ | ✓ | Assigned | — | — | — | Atomic occupancy/exclusivity checks |
| Confirm Placement | ✓ | ✓ | ✓ | Assigned | — | — | — | Dedicated RPC; Salesperson must be assigned to Placement or Opportunity; full financial satisfaction required |
| Change sale price | ✓ | ✓ | ✓ | L | — | V | — | Salesperson discount limits are open |
| Cancel Held/Reserved Placement | ✓ | ✓ | ✓ | Assigned | — | V | L | Advertiser may request cancellation; staff executes it |
| Cancel Confirmed Placement | ✓ | ✓ | ✓ | — | — | L | L | Finance coordinates impact; Advertiser requests only |
| View commission-related data | ✓ | ✓ | ✓ | Own | — | — | — | Commission formula remains undefined |

## Artwork and proof permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View Artwork Package/proofs | ✓ | ✓ | ✓ | Assigned | ✓ | — | Own | Proof/file access tenant- and record-scoped |
| Request artwork | ✓ | ✓ | ✓ | Assigned | ✓ | — | — | Request authority may be narrowed later |
| Submit artwork/assets | ✓ | ✓ | ✓ | Assigned | ✓ | — | Own | Actor/source attribution required |
| Create design/proof version | ✓ | ✓ | — | — | ✓ | — | — | Versions immutable |
| Send proof | ✓ | ✓ | — | — | ✓ | — | — | Exact version and recipient recorded |
| Request revision | ✓ | ✓ | ✓ | Assigned | ✓ | — | Own | Staff acting for advertiser records true requester |
| Approve proof | ✓ | ✓ | — | — | — | — | Own | Advertiser approval requires an authorized contact; Designer cannot approve |
| Mark Artwork Print Ready | ✓ | ✓ | — | — | ✓ | — | — | Requires current approved version |
| Replace/delete approved version | — | — | — | — | — | — | — | Never permitted; create new version |

## Invoice, payment, and reporting permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View Invoice summary | ✓ | ✓ | ✓ | Assigned | — | ✓ | Own | Sales views commercial status; not payment method details |
| View full billing/payment details | ✓ | ✓ | — | — | — | ✓ | Own | Mask sensitive method data |
| Create/edit Draft Invoice | ✓ | ✓ | — | — | — | ✓ | — | Sales may request billing via task/workflow |
| Send Invoice | ✓ | ✓ | — | — | — | ✓ | — | Sent content immutable |
| Void Invoice | ✓ | ✓ | — | — | — | ✓ | — | Reason and audit required; approval threshold open |
| Record Payment result | ✓ | ✓ | — | — | — | ✓ | — | Advertiser may initiate future processor payment, not set status |
| Initiate/record Refund | ✓ | ✓ | — | — | — | L | — | Finance up to configured threshold; above threshold/full Invoice requires Owner/Admin approval |
| Apply Advertiser Credit | ✓ | ✓ | — | — | — | ✓ | — | Same advertiser, organization, and currency only |
| Manually change Payment Allocation | ✓ | ✓ | — | — | — | ✓ | — | Reason and allocation history required |
| View campaign costs/profit | ✓ | ✓ | L | L | — | ✓ | — | Sales visibility and margin granularity require approval |
| View sales reports | ✓ | ✓ | ✓ | Own | — | L | — | Finance limited to needed financial dimensions |
| View financial reports | ✓ | ✓ | L | — | — | ✓ | L | Advertiser only own statements/invoice history |
| Export financial data | ✓ | ✓ | — | — | — | ✓ | L | Advertiser exports own documents only; audit exports |

## Implemented Phase D controlled-workflow matrix

This table is the exact implemented authority for Phase D and supersedes broader future-facing invoice/deposit language elsewhere in this document. `Yes` still requires one active membership in the requested active Organization, an active profile whose selected Organization matches, and valid tenant-scoped inputs.

| Operation | Owner | Administrator | Finance | Sales Manager | Designer | Assigned Salesperson | Unassigned Salesperson | Advertiser |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Create full-sale-price payment requirement | Yes | Yes | Yes | No | No | No | No | No |
| Record payment receipt | Yes | Yes | Yes | No | No | No | No | No |
| Clear payment receipt | Yes | Yes | Yes | No | No | No | No | No |
| Allocate receipt to Placement | Yes | Yes | Yes | No | No | No | No | No |
| Record allocation reversal | Yes | Yes | Yes | No | No | No | No | No |
| Create full payment waiver | Yes | Yes | No | No | No | No | No | No |
| Confirm Reserved Placement | Yes | Yes | No | Yes | No | Yes | No | No |
| View campaign production readiness | Yes | Yes | Yes | Yes | Yes | No | No | No |
| Release campaign to Ready for Print | Yes | Yes | No | No | Yes | No | No | No |
| Generic transition Proofing to Ready for Print | No | No | No | No | No | No | No | No |
| Cancel a Proofing or released production Campaign | Yes | Yes | No | No | No | No | No | No |

The production-readiness view is advisory and authenticated-only. Owner, Administrator, and Finance receive precise safe financial blocker classes and the aggregate conflict indicator. Sales Manager and Designer receive only coarse `financial_not_ready`, no financially satisfied count, no amounts, no evidence identifiers, and no hidden-financial-conflict oracle. The view cannot mutate or release a Campaign.

Every Phase D operation denies unauthenticated callers, inactive users/memberships/Organizations, foreign-Organization identifiers, wrong-selected-Organization context, ambiguous membership context, and unsupported roles. Direct browser and service-role access to financial, confirmation, and production-release evidence tables is denied; authenticated execution of a named RPC does not grant direct table authority.

## Implemented Phase E production-handoff matrix

`Yes` requires one active membership in the selected active Organization, an active profile, valid tenant-scoped inputs, the required current Campaign state, and valid immutable evidence. Assigned and unassigned Salespeople have the same Phase E denial.

| Operation | Owner | Administrator | Finance | Sales Manager | Designer | Assigned Salesperson | Unassigned Salesperson | Advertiser |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| View production readiness | Yes | Yes | Yes | Yes | Yes | No | No | No |
| Release to Ready for Print | Yes | Yes | No | No | Yes | No | No | No |
| Create production package | Yes | Yes | No | No | Yes | No | No | No |
| Read/download production package | Yes | Yes | No | No | Yes | No | No | No |
| Submit to printer | Yes | Yes | No | No | Yes | No | No | No |
| Generic Ready for Print to Sent to Printer | No | No | No | No | No | No | No | No |
| Cancel Ready for Print Campaign | Yes | Yes | No | No | No | No | No | No |
| Cancel Sent to Printer Campaign | Yes | Yes | No | No | No | No | No | No |
| Advance Sent to Printer to Mailed or Published | Yes | Yes | No | No | No | No | No | No |
| Advance Mailed or Published to Completed | Yes | Yes | No | No | No | No | No | No |

Production package and printer-submission evidence tables have RLS enabled, zero policies, and no direct `PUBLIC`, `anon`, `authenticated`, or `service_role` table privileges. Package preparation/finalization and exact asset/manifest resolution are trusted service boundaries. The authenticated browser projection contains no hashes or internal evidence identifiers; it exposes structured printer specifications, a current integrity result, and safe immutable submission readback. Authenticated mutation remains limited to the dedicated printer-submission RPC. Unauthorized roles retain normal permitted Campaign access but receive no package loader, package details, downloads, or controls.

## Task, activity, and audit permissions

| Action | Owner | Administrator | Sales Manager | Salesperson | Designer | Finance | Advertiser | Notes |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| View organization Tasks | Yes | Yes | Domain/personal | Assigned/created plus current relation authority | Domain/personal | Domain/personal | No | A Task never grants relation access; current related-domain authority is rechecked |
| Create relationless Task | Yes | Yes | Self-assigned | Self-assigned, or unassigned only with explicit description | Self-assigned | Self-assigned | No | Owner/Admin may leave it unassigned or use any permitted assignee |
| Create generic related Task | All generic domains | All generic domains | Legacy sales domains plus Client, Client Service, Service Obligation | Assigned legacy domains plus primary-owned Client, visible non-Draft Client Service, active Service Obligation | Campaign, Placement, Artwork Package, Production Package, Printer Submission | Legacy finance domains plus Client and non-Draft Client Service | No | Generic selection excludes Service Obligation Occurrence; target must independently see new Phase G relation |
| Create Task from Service Occurrence | Yes | Yes | No | No | No | No | No | Deliberate only; Occurrence must be Open; one active handoff per Occurrence |
| Assign/reassign Service Occurrence Task | Active Owner/Admin target | Active Owner/Admin target | No | No | No | No | No | Target Membership and Profile active; Task assignment grants no Occurrence visibility |
| Assign Task | Any active internal member | Any active internal member | Owner, Administrator, Sales Manager, Salesperson, Designer | Self only | Owner, Administrator, Designer | Owner, Administrator, Finance | No | Target Membership and Profile must both be active; unassign is permitted within Task authority |
| Start/return/complete/cancel/edit active Task | Yes | Yes | Visible domain/personal | Visible assigned/created Task with current relation authority | Visible domain/personal | Visible domain/personal | No | Completed and Canceled are terminal; no Phase F reopen |
| Create Task from attention | Visible F1 row | Visible F1 row | Visible F1 row | Visible assigned F1 row | Visible F1 row | Visible F1 row | No | Deliberate only; one active Task per condition; F1 is revalidated |
| View normalized Task history | Same as Task | Same as Task | Same as Task | Same as Task | Same as Task | Same as Task | No | No raw event JSON or internal identifiers |
| View Task Follow-Up | Same as active Tasks | Same as active Tasks | Same as active Tasks | Same as active Tasks | Same as active Tasks | Same as active Tasks | No | Overdue, Urgent, or inactive assignee only; cannot create a Task |
| Terminalize Task versus Occurrence | Independent | Independent | Independent where Task command is visible | Independent where Task command is visible | Independent where Task command is visible | Independent where Task command is visible | No | Task completion/cancellation never resolves Occurrence; Occurrence satisfaction/waiver never terminalizes Task |
| Add Activity Event/note | ✓ | ✓ | ✓ | Assigned | L | L | L | Event visibility depends on content classification |
| Edit/delete Activity Event | — | — | — | — | — | — | — | Correction is appended; retention admin process not normal use |
| View scoped Audit Events | ✓ | ✓ | Sales | — | — | Finance | — | Sensitive values redacted |
| Edit/delete Audit Event | — | — | — | — | — | — | — | Never through normal application use |

## Record-level and field-level rules

1. **Assigned Salesperson scope:** Assignment through Opportunity, Placement, Advertiser account assignment, or Task must be explicit. Merely creating a record does not grant permanent access after reassignment.
2. **Designer minimum data:** Company name, relevant location, production contact, placement specification, deadlines, and artwork history. Hide invoices, payments, margins, unrelated sales notes, and unrelated contacts.
3. **Finance minimum data:** Company/billing contacts, invoice lines, payment/refund history, campaign/placement identifiers, sale amounts, and costs. Hide artwork files and unrelated pipeline notes.
4. **Advertiser portal:** Resolve active Advertiser Portal Memberships, require one explicit advertiser context, and filter every record by that advertiser plus current organization. Switching context requires a separate grant and authorization check. Internal notes, audit events, other advertisers, internal costs/profit, salesperson commission, and unshared tasks are excluded.
5. **Salesperson finance view:** May see price, invoice state, and outstanding amount for assigned sales needed for follow-up; payment method details and refund controls are excluded.
6. **Attachments:** File authorization is evaluated on every access, including expiring download links; knowing a file URL is insufficient.

## Permission-change and denial behavior

- Permission changes take effect on subsequent authorization checks and invalidate active access as soon as practical.
- Reassignment may remove Salesperson access but never changes historical actor attribution.
- Denied requests return no information that confirms existence of another tenant's or out-of-scope record.
- High-impact operations require explicit confirmation, reason, and audit even when role permits them.
- System automation operates as a named System actor with narrowly scoped service permission and creates audit events.

## Open questions requiring founder approval

1. May Sales Manager override category exclusivity and cancel campaigns before production?
2. What discount/price-change limits apply to Salespeople?
3. What evidence must Owner/Administrator retain when recording approval received outside the portal?
4. Which organization-wide sales and margin data may Salespeople see beyond their own commission data?
5. Can Administrators view/export the full audit log, including ownership and billing-plan events?
6. What constitutes assignment of an Advertiser to a Salesperson: direct account ownership, active Opportunity, active Placement, or any combination?
7. Are custom roles/permissions anticipated, or will fixed roles remain authoritative for the first release?
