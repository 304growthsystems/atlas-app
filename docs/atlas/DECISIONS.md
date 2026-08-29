# Atlas Engineering Decisions

Use this log for cross-cutting engineering/product direction not already governed by
[Founder Decisions](../FOUNDER_DECISIONS.md). Add dated entries; never rewrite historical
decisions silently. Domain policy still belongs in the founder decision log.

## 2026-08-28: Trusted Website sources are platform-owned public-key configuration

Trusted Website source provisioning reuses the individual managed-Client platform capability;
Owner, Administrator, and delegated provider roles alone never grant it. The database resolves
actor-bound managed Client and Sales routing candidates, stores only a canonical raw Ed25519 public
verification key, and makes Organization targeting immutable for the lifetime of a source. The
public source identifier is initial-delivery configuration, not tenant authority: it is returned
once, omitted from replay/readiness, and every signed intake derives target and routing from the
private registry. Key rotation and bounded policy changes append immutable version evidence. Safe
failure health is recorded only after signature verification and contains no body, signature,
contact data, source identifier, or key material. Local readiness never implies Sites Studio hosted
or production configuration.

## 2026-08-28: Initial Client access is a one-time identity-bound grant

Initial Owner and optional initial Administrator access is issued only by the individual managed-
Client platform capability and is fixed to one provisioned Organization, exact role, and normalized
email. PostgreSQL generates the opaque acceptance secret and stores only its SHA-256 checksum; the
manual-delivery link is returned only by the first issuance execution and is absent from replay
evidence and later projections. Acceptance requires an authenticated matching identity and
atomically creates the Profile/Membership, selects the Organization, and records immutable evidence.
Invitation acceptance is not general Membership administration, ownership transfer, provider
delegation, module selection, Direct Mail entitlement, or email delivery.

## 2026-08-27: Managed Client provisioning is an individual platform capability

Managed Client creation is not Organization onboarding and is never implied by Owner or
Administrator role. A private platform record grants one active provider operator the capability
while PostgreSQL revalidates their direct provider context. One transaction owns Organization
creation or stale-safe selection, IANA confirmation, general modules, managed relationship, first
individual assignment, invitation preparation, immutable evidence, and operation replay. Assignment
scope must remain within relationship scope and selected modules. Direct Mail is structurally absent,
and capability revocation is terminal. Browser candidates are actor-bound opaque locators, not
capabilities; the database revalidates every authority and eligibility fact at mutation time.

## 2026-08-24: Managed Lead history is one role-projected immutable timeline

Managed Lead Detail resolves one actor-bound key in PostgreSQL and derives history solely from the
accepted immutable contact-attempt aggregate. Provider authority remains relationship-, assignment-,
Sales-scope-, and effective-role-bound. Direct Client Owners and Administrators receive team-level
progress without provider context, attempt summaries, or individual operator attribution. Arbitrary
manual leads are never deduplicated by personal data; stable source deduplication requires a future
authoritative source-submission identity.

## 2026-08-24: Managed Lead Portfolio applicability is explicit

Managed Lead attention is a bounded provider-context Sales projection, not a browser join and not a
duplicate queue. A current managed operator without Sales delegation receives an explicit
non-applicable result; a direct Client actor is denied. Healthy Portfolio language requires every
applicable Service, Request, and Sales projection to be complete and untruncated, with valid Client-
local time and no active lead stranded behind invalid assignee authority. New-lead, contact-deadline,
follow-up, and qualified-action categories derive only from authoritative lead state and immutable
attempt transitions.

## 2026-08-24: Collaboration destinations are actor-bound locators

Client Home links only evidence with an accepted focused workflow. Request links reuse the existing
current-actor Request key; finalized-report links use an immutable snapshot key resolved by one
exact PostgreSQL function rather than filtering bounded history in application code. Locators grant
no authority: selected Organization, role, entitlement, managed relationship, assignment, scope,
sensitivity, state, and current visibility remain authoritative at destination load and mutation.
Report history is a separate bounded view. The current Request lifecycle has no correction-return
transition, so no correction destination is inferred from response labels or free text.

## 2026-08-23: Managed leads remain distinct from Direct Mail Opportunities

Generic managed-service demand uses a narrow private lead aggregate. Direct Mail Opportunities
require Advertiser and campaign-oriented commercial semantics and cannot truthfully represent every
managed-service lead. The new aggregate is available only in current delegated Sales context, has
an explicit assignee and durable contact attempts, and exposes no public intake endpoint.

## 2026-08-23: Sites and starter packages require authoritative contracts

Atlas Core does not infer Sites Studio status. The Studio currently declares itself independent and
publishes no stable cross-product identity or event contract, so integration is parked pending an
approved versioned boundary in both products. No 304 starter Service package is seeded until
included services, pricing, eligibility, and approval rules are authoritative.

## 2026-08-23: Client Home is a complete direct-client projection

Client Home is selected-Organization-wide and limited to direct Owners and Administrators. It uses
one bounded database projection rather than composing provider work in the browser. Claims that 304
is working on an item require active relationship, assignment, and scope evidence. Empty or healthy
language requires complete, untruncated Client-local evaluation. The latest report means the latest
immutable finalized snapshot; drafts and live preview never appear.

## 2026-08-23: Client Service reports are immutable bounded evidence

Client Service Reporting derives live preview facts in PostgreSQL and persists only finalized
snapshots. A delegated operator must hold Reporting and every underlying source scope; direct
Client Owners and Administrators receive finalized history only. Operator summary and priorities
are normalized safe snapshot fields, while occurrence and Request metrics remain database-derived.
Incomplete or truncated source evaluation cannot be finalized. Corrections append a superseding
revision, and restricted Requests are omitted rather than represented by misleading partial facts.

## 2026-08-18: Atlas is the 304 Growth Systems operator system

Atlas prioritizes actionable operational decisions for one operator managing many 304
Growth Systems clients. Reporting supports action; decorative dashboard analytics do
not define the product.

## 2026-08-18: Attention is derived, not duplicate workflow state

Operator Command Center items should extend existing role-safe attention/read models
and derive from authoritative workflow evidence. Persist new state only when the domain
cannot safely express the required fact and a separately reviewed contract justifies it.
This complements FD-020 in [Founder Decisions](../FOUNDER_DECISIONS.md).

## 2026-08-18: Sites Studio remains separate

Atlas Sites Studio is a separate repository and product. Atlas must not absorb its
editing, publishing, schema, or roadmap concerns. Future interoperability requires an
explicit stable integration contract and its own approved milestone.

## 2026-08-18: Autonomous milestone ownership

Within approved scope, the lead agent owns implementation through local commit,
including delegation, review, repair, and validation. Human interruption is reserved
for the narrow [stop conditions](ENGINEERING_STANDARD.md#stop-conditions), not ordinary
engineering failures.

## 2026-08-19: Command Center correlation is lineage-bound

Cross-queue correlation is permitted only where Atlas already has authoritative lineage:
an attention-derived Task's source key or a Service-occurrence Task's immutable relation.
Manual Tasks are never merged by matching titles or broad entity relations. Correlation
keys are opaque server DTO fields, not presentation identifiers or workflow state.

## 2026-08-19: Human-authored Task content is restricted by default

Current Task writers accept arbitrary human text, so PostgreSQL classifies every Task
fail-closed as restricted. Supervisors and creator/assignee lineage may read its content;
other already-authorized domain readers receive fixed redaction. A future broader
classification requires a controlled writer that proves content safety and must never
silently downgrade existing Tasks.

## 2026-08-19: Upcoming means seven organization-local days

The Command Center's bounded upcoming production window is the next seven dates in the
selected Organization's valid IANA timezone. This transparent operator policy is not a
severity score. Invalid timezone configuration emits one role-safe blocker instead of
allowing server/browser-local date guesses.

## 2026-08-19: Focus references are locators, not capabilities

Record-specific Command Center destinations may use a domain-specific resolver over an
opaque `ccn1_` reference only when PostgreSQL rechecks current selected-Organization
visibility and actionability. The reference grants no authority and stale, forged, foreign,
or resolved references return no destination. Singleton selected-Organization configuration,
such as timezone, uses a stable route with server-derived Organization context instead of an
opaque record key. This is a narrow navigation pattern, not a universal routing framework.
Mutation forms for singleton configuration may carry an opaque render-time context key to
detect selected-Organization changes across tabs; the server still derives all authority.

## 2026-08-19: Production handoff extends the existing evidence chain

Production Handoff V1 reuses the authoritative Campaign readiness, immutable production
release, production package, secure download, and printer-submission workflows. It does not
introduce a printer-integration abstraction or duplicate lifecycle state. The authenticated
operator projection is hash-free and exposes only structured package contents, current
integrity, and safe submission evidence. Full manifest integrity data remains service-only;
the download route verifies it before emitting a hash-free manifest projection.
First printer submission must revalidate current package, Artwork, and Storage lineage, and
same-state exact package replay must re-download and rehash the complete ordered preflight
payload. Later-state replay remains historical. Stale package evidence is a non-actionable
Command Center blocker rather than a printer action. Physical delivery,
mailing/publication proof, completion, and renewal require a later closeout contract.

## 2026-08-19: Fulfillment evidence, not schedule, closes production

The existing `Mailed or Published` state is the authoritative real-world fulfillment point;
printer completion does not justify a new Campaign state. Planned publication dates and
mailing quantities drive operator attention but never prove occurrence. Owners and
Administrators must record immutable actual mailing/publication evidence against the exact
submitted package before a separate atomic command can complete its fulfilled Placements and
Campaign. Open invoices remain collectible and do not block completion. Submitted package
drift fails closed and requires investigation or cancellation; silent rebuild would rewrite
historical handoff evidence and therefore requires a future explicit versioning contract.

## 2026-08-19: Renewal candidates are derived; renewal Opportunities are deliberate

A completed Campaign and completed Placement may produce one role-scoped renewal candidate for
an active Advertiser, but the candidate is read-model evidence rather than a persisted workflow
state. Atlas creates a new `renewal_due` Opportunity only after an authorized human selects a
follow-up date. That Opportunity keeps immutable source Campaign and Placement lineage while
leaving Campaign assignment and estimated value empty; it never reopens or copies production,
Artwork, or financial state. Outstanding receivables remain a coarse separate warning and do not
block renewal follow-up. Opaque candidate references locate authoritative history but grant no
authority. One active renewal per source Campaign and Advertiser, transactional replay evidence,
and row/advisory locking define deduplication and concurrency behavior.

## 2026-08-20: Timezone validity and confirmation are separate facts

A valid Organization timezone value does not prove that an operator deliberately selected it.
Atlas therefore stores confirmation evidence separately and clears it whenever the timezone later
changes without fresh evidence. New onboarding records value and confirmation atomically through
PostgreSQL; legacy values remain unchanged and unconfirmed unless matching immutable update audit
evidence already exists. Unconfirmed configuration blocks complete-window healthy semantics.
Owners and Administrators may resolve it through selected-Organization, context-keyed, stale-safe
settings; other internal roles receive only coarse nonactionable attention. Date-relative workflow
urgency and scheduled Service attention remain suppressed until confirmation; non-date workflow
blockers and durable Task follow-up do not depend on calendar confirmation.

## 2026-08-20: Reservations consume one eligible Opportunity deliberately

The general reservation command remains compatible when no eligible active Opportunity exists.
When one exists, Atlas may preselect it; when several exist, a human must choose one. PostgreSQL
never auto-merges, closes, or marks alternatives lost. A selected reservation uses an opaque key
and immutable operation identity, locks and revalidates Organization, actor role/assignment,
Advertiser, Campaign, slot, category, and Opportunity state, then creates one Placement and moves
only that Opportunity to `reserved`. One active Placement per renewal Opportunity is the database
backstop; established general multi-slot sales remain compatible. Assigned Salespeople may complete their own renewal reservation but cannot perform a
general direct reservation. Browser-facing Opportunity, selected Advertiser, and continuation
Campaign context uses opaque keys; narrow PostgreSQL resolvers restore authority server-side.
Prior payment, Artwork, production, fulfillment, closeout, audit, and
operation evidence is never copied. Campaign sale pricing remains available where required for the
sale, while Campaign cost inputs stay projected only to Owner, Administrator, and Finance roles.

## 2026-08-20: Membership tables are not application read models

Organization Membership rows bind user identity, tenant authority, role, and lifecycle and therefore
must not be directly selectable by application roles. Current workspace context is a caller-only,
no-argument server projection. Organization selection uses a separate self-only projection with an
opaque key bound to user and Organization; the key is only a locator and PostgreSQL revalidates the
Profile lifecycle, internal Membership, and active Organization under serialized row locks. A
missing Profile may be recreated only for an authenticated user with an already-active internal
Membership; an archived Profile remains denied. Member labels remain
available only through documented Owner/Administrator, Sales Manager sales-team, or authorized
Artwork-lineage projections, with unsafe identity-shaped presentation values replaced by neutral,
ordinally disambiguated labels. Invitation, removal, role mutation, and ownership transfer require
separate identity and continuity contracts.

## 2026-08-20: Reservation transaction victims share one safe conflict contract

Campaign transition and reservation may each hold valid authority while PostgreSQL resolves their
concurrent lock conflict. A deadlock or serialization victim is therefore reported through the
retryable `RESERVATION_CONCURRENT_STATE_CHANGE` contract rather than a raw database failure. This
does not make the token successful or globally acceptable: each supported reservation race must
prove its valid serialization outcomes and exact operation-specific loser token. Mutually exclusive
slot reduction and reservation still require exactly one winner. Campaign transition and
reservation may both commit when reservation completes first because the subsequent transition
remains valid. Every outcome must preserve authoritative state, leave no orphaned Placement,
Opportunity, audit, Task, or operation evidence, and clean up completely.

## 2026-08-20: Service Catalog mutations use code plus rendered version

The browser-facing Service Catalog never receives a Service Definition UUID. Its safe read model
uses the immutable Organization-scoped Service code as a locator and PostgreSQL still resolves the
selected Organization, actor, role, and current Definition under lock. Edit, activation, and
retirement commands bind that code to the rendered `updated_at` version. Exact operation replay is
checked before stale comparison so a retry preserves its first immutable snapshot after later
state changes; changed reuse conflicts and stale failures consume no operation identity.

Catalog lifecycle remains distinct from Client Service delivery. Owner and Administrator manage
the full lifecycle, Sales Manager manages Draft identity only, Finance sees Active and Retired,
Salesperson and Designer see Active only, and external roles are denied. Retirement is terminal
and therefore requires explicit confirmation in the operator UI. Only roles already authorized to
create Client Services receive the catalog-to-Client assignment path.

## 2026-08-20: First-use readiness is derived factual evidence

Controlled-pilot setup is not a persisted checklist, workflow gate, or alternate Command Center
health state. Atlas derives it from the selected Organization's confirmed valid timezone and its
Active Service, Client, Client Service, and Service Obligation chain. Any supported Obligation
schedule may satisfy the factual foundation; recurring work is used only where the Service model
requires it. Owner and Administrator receive missing-step detail. Other internal roles receive
only a coarse configured-or-administrator-required result, and external roles are denied.

Readiness destinations are fixed application routes, not database-provided capabilities. A
configured foundation does not claim that all workflows, billing, automation, integrations, or
production operations are ready. Command Center's "No current attention required" remains an
independent complete-window statement about visible attention only.

## 2026-08-20: Client Operations is a platform-provisioned general module

Client Operations availability is authoritative PostgreSQL configuration, not a role, browser
claim, navigation flag, or customer-managed preference. It represents an optional general Atlas
Service Delivery module that may be commercially provisioned to ordinary customer Organizations;
it is not private 304-only intellectual property. Existing and new Organizations are enabled to
preserve accepted behavior. A false or missing authority row denies the module's resource, Client
Service, Service Obligation, and Occurrence contracts through the shared Client resolvers.
Anonymous, authenticated, and service application roles cannot read or mutate the authority table;
internal users receive only one boolean for their active selected Organization.

Application navigation and route composition mirror this authority but never replace database
checks. Atlas Core Client identity remains conceptually distinct from this optional delivery module;
the accepted V1 boundary is retained for compatibility pending a coordinated Core-identity split.
When Client Operations is disabled, dependent Service attention/readiness composition is omitted,
not converted into a zero count or complete-window healthy statement. Direct Mail uses a separate
private entitlement. Independent Service Catalog, workflow attention, and Human Task capabilities
remain separate contracts.

## 2026-08-20: Client 360 reports derived facts, not health

Client 360 is a selected-Organization read model over existing Client resources and Service delivery
state. It persists no summary or checklist. Primary relationship readiness requires an Active
Contact or Location carrying the normalized `primary` purpose. Current Client Services are Draft,
Active, or Paused; delivery counts include only Active Obligations and open materialized Occurrences
whose Client Service and Obligation are both Active.

An open Occurrence count of zero means only that no matching current Occurrence row is materialized.
It does not prove that future work was generated, all delivery is complete, or no attention exists.
Owner, Administrator, Sales Manager, and the assigned Salesperson may receive operational facts.
Finance receives only current and Active Service counts already visible in its commercial read
model. The summary contains no identifiers, names, contact details, locations, or hidden-row counts.

## 2026-08-21: Local browser acceptance owns deterministic fixture cleanup

The accepted Chromium launcher owns its fixed local Owner and generated first-run identities. It
must remove prior fixture residue before provisioning and repeat cleanup in `finally` after success,
failure, focused execution, or interruption. PostgreSQL derives only Organizations belonging to
those fixture identities, deletes Organization-scoped application rows and Artwork Storage paths,
and verifies no Organization residue. Supabase Admin deletes Auth users so GoTrue identity/session
relationships are not bypassed. Service-role authority remains local, server-only, transient, and
absent from Playwright. Cold development compilation receives a bounded explicit wait rather than
being mistaken for an authentication failure.

## 2026-08-21: Direct Mail is a separate private Organization capability

Direct Mail authority is private platform configuration, not a role, browser flag, Client
Operations setting, or customer preference. Application roles cannot inspect or mutate its table;
an internal user receives only a boolean for the active selected Organization. Explicit disabled
authority overrides all historical evidence. Existing Campaign evidence may preserve a legacy
tenant only while no explicit authority row exists, allowing migration compatibility without
letting a new campaign-free Organization self-enable through an RPC.

PostgreSQL remains authoritative. Explicitly authenticated Direct Mail entry points retain their
accepted owners and workflow bodies but first enforce selected entitlement after established
authentication/context error precedence. Campaign raw reads and Artwork storage predicates use the
same authority. Direct Mail-related Tasks are filtered or denied while generic, Client, and Service
Tasks remain available. Client Operations keeps its general customer-eligible meaning.

Application navigation, Dashboard composition, route layouts, and page-level data access mirror
the projection. Page checks are required in addition to layouts because Next.js may render parent
and child segments in parallel. Disabled capability produces a coarse not-found surface and omits
Direct Mail attention, actions, summaries, and health claims. Only the loopback-guarded disposable
acceptance bootstrap provisions Direct Mail automatically; a production provisioning interface is
not implied.

## 2026-08-21: Client Service onboarding composes evidence instead of storing progress

Client Service onboarding is a presentation over accepted selected-Organization read models and
commands, not a new workflow aggregate. Its stages are satisfied only by current primary Contact
and Location evidence, a current and then Active Client Service, an Active Obligation, and a
materialized open Occurrence. A zero Occurrence count says only that no current work row is
materialized; it does not claim healthy delivery or automatic generation.

The guide may narrow existing controls to the activation task but cannot redefine their authority
or lifecycle. Pause, end, and retirement are intentionally absent because they are not onboarding
actions. Existing PostgreSQL commands continue to own selected Organization, role, owner
eligibility, transition validity, replay, stale behavior, and operation evidence. Completion points
to Command Center and Client 360 rather than introducing a separate completion record. External
Client identity, invitations, and portal access are not implied.

## 2026-08-22: Managed authority is explicit and archived-membership-backed

A managed-service relationship is private platform-provisioned authority from one provider
Organization to one client Organization. Relationship revocation is terminal; a later engagement
requires a new relationship row and new platform operation while historical lineage remains
immutable. Relationship and assignment scopes use the bounded families Client Core, Sales,
Service Delivery, Client Requests, Reporting, and Financial Read. Financial write and Direct Mail
are never inherited.

Each provider operator has an individual active provider Membership and an explicit assignment.
Atlas creates an archived client execution Membership only to satisfy same-Organization foreign-key
and audit lineage. That row is not application authority and does not enter ordinary Membership
selection, RLS, Finance, Task, Direct Mail, or legacy RPC checks. Managed context is separately
marked on the Profile and revalidated with provider, relationship, assignment, role, scope, selected
client, execution lineage, and client entitlement on every supported resolver. V1 opts in Client
Core and Service Delivery only; other scope families remain truthful future authority boundaries.

## 2026-08-22: Security dependency remediation stays narrow and aligned

Atlas resolves the accepted six-high npm audit baseline by aligning `next` and
`eslint-config-next` at `16.3.2` and allowing their compatible lockfile ranges to select patched
PostCSS, Sharp, Nano ID, JS-YAML, and Brace Expansion releases. No package override or forced audit
rewrite is introduced. Direct framework exposure is treated separately from build- and lint-only
transitive paths, but every actionable compatible fix is applied and validated against the full
local product baseline.

## 2026-08-22: Provider portfolios aggregate only delegated authoritative evidence

The Managed Client Portfolio is a provider-context PostgreSQL projection, not a browser join or an
analytics cache. It derives authorized managed Clients from the authenticated operator's active
provider Membership, assignment, relationship, Service Delivery scope, archived execution lineage,
client entitlement, and underlying effective role. It currently projects due/overdue open Service
Occurrences, seven-day upcoming Service Obligations, and recently satisfied Occurrences. Waiting on
Client and Waiting on External Party remain explicitly unsupported until their own aggregates exist.

Portfolio item keys are actor- and assignment-bound opaque references. Entry revalidates current
authority and evidence in one transaction before changing Profile context. Focus and resolution
revalidate the active managed context, and occurrence completion or waiver preserves the accepted
operation replay contract. Context-changing Server Actions invalidate the root workspace layout so
the Organization name, managed-context marker, and navigation reflect database authority
immediately.

No-attention language requires a nonzero evaluated relationship set, confirmed valid client
timezones, evaluation of every implemented queue, no truncation, and no query failure. Any missing
clock, truncation, or read/parser failure yields incomplete or unavailable language without a health
claim. Responsibility is the provider operator; no Client or external blocker is inferred from raw
Tasks, notes, or absence of evidence.

## 2026-08-23: Client Requests own the external-response lifecycle

Client Requests are a distinct private aggregate rather than a Human Task subtype. REQUESTED,
RECEIVED, RESOLVED, and CANCELED are PostgreSQL-owned states with immutable transition and operation
evidence. Exact source lineage prevents only proven duplicates; unrelated manual Requests may
coexist. The external channel records how a Request was communicated and never claims Atlas sent a
message. Restricted projection follows explicit creator, responsible-owner, supervisory,
Client-response, and provider-delegation lineage and otherwise redacts content and capabilities.

REQUESTED is authoritative Waiting on Client evidence; RECEIVED is Human Review Required. Client
and provider attention no longer infer those states from Tasks or notes, and complete-window health
requires successful bounded Request evaluation alongside Service evaluation. Organization-local
due dates determine urgency.

V1 rejects linked Task identifiers because no accepted delegated Task authority and atomic
cross-domain transition contract exists yet. It also omits uploads because private Artwork Storage
is purpose-bound and cannot truthfully provide a generic Request attachment, malware-scanning, or
safe filename contract. Both are later coherent milestones. Ordinary text fields reject
credential-like, payment-card-like, and Unicode format-control content; credentials must travel
through a separate secure channel.

## 2026-08-23: Delivery Playbooks configure accepted aggregates

A Service Delivery Playbook is a private Service-Definition-owned identity with monotonic versions,
not a workflow designer or alternate work engine. Draft content is replaceable under a stale-safe
revision. Activated content is immutable, activation retires the prior active version, and existing
Client Services never auto-upgrade. A new draft is the only edit path after activation.

Application is a single PostgreSQL transaction over the accepted Client Service, Service
Obligation, and Client Request commands. The operator must explicitly select an eligible Owner or
Administrator and a first delivery date. Request-bearing versions additionally require current
Client Request scope. Deterministic child operations and `atlas.playbook` source lineage prevent
duplicate obligations, Requests, and evidence while preserving exact replay.

V1 keeps one shared responsible role because Client Services have one delivery owner and
obligations have no independent assignee. Completion evidence remains the accepted required
summary. Task templates, recurring Request generation, configurable evidence policy, and adoption
of existing Client Services are omitted rather than simulated. Generic Request attachments remain
parked because Artwork Storage is purpose-specific and Atlas has no accepted generic malware-
scanned immutable upload contract.

## 2026-08-23: Client activity is a bounded evidence projection

Client Activity Timeline V1 derives a Client-specific view from accepted immutable Client,
Contact, Location, Client Service, occurrence, resolution, and Client Request evidence. Atlas does
not persist a duplicate generic activity stream. Opportunity audit payloads, Tasks, organization-
level managed relationship events, financials, and Direct Mail remain absent until each has an
exact Client attribution and safe role projection.

Direct timeline reads are Owner/Admin only. Managed reads require current `client_core` authority;
Service and Request event families independently require `service_delivery` and `client_requests`.
Restricted Request detail is replaced by a generic label, and actors are categorized rather than
named. Every result uses actor-bound opaque keys and contains no source identifiers or payloads.

The projection computes 30- or 90-day windows in the confirmed selected Organization timezone and
returns at most 50 newest events. Truncation is incomplete by definition. Missing timezone
authority returns an incomplete sentinel rather than an empty-history claim. Only a complete,
untruncated zero-row evaluation may say no supported activity was recorded.

## 2026-08-24: General Sales is separate from Direct Mail production

The accepted legacy Opportunity aggregate is structurally Direct Mail-specific because Advertiser,
Campaign, Placement, reservation, production, and payment-confirmation semantics determine its
lifecycle. General Sales uses one separate `general_sales_opportunities` aggregate with New,
Qualified, Proposal, Decision, Won, and Lost stages. The legacy table and enum remain unchanged;
any future compatibility is an explicit link, never implicit stage or financial synchronization.

Every active general Opportunity requires one currently eligible owner, a canonical next action,
and a due timestamp. Won and Lost are terminal. Service interests are same-Organization Active
Service context and do not create Client Services or delivery work. Estimated value is optional
integer minor-unit evidence paired with the selected Organization currency and projected only by
PostgreSQL to authorized Sales readers.

Direct access follows selected-Organization Sales authority. Delegated access also requires current
provider Membership, relationship, individual assignment, Sales scope on both, archived execution
lineage, and effective Sales role. Immutable events and operation evidence preserve exact replay;
actor-bound opaque references are revalidated on every read and mutation.

## 2026-08-24: Qualified managed Lead conversion is explicit and terminal

A managed Lead converts only through one Qualified-only transactional command. Conversion changes
the Lead to the distinct terminal `converted` state, preserves contact-attempt history, creates one
New General Sales Opportunity with private same-Organization source lineage, and records immutable
conversion and Opportunity evidence. It does not reinterpret manual `closed_won`, copy prior
operation identities or provider-only notes, or create Client, Service delivery, or Direct Mail
state.

Current managed Sales authority and current Lead ownership are checked before exact replay. Exact
replay is returned before stale evaluation; changed replay conflicts; distinct concurrent attempts
serialize on the Lead and the loser leaves no Opportunity or evidence residue. Owner and Service
eligibility are revalidated under the same transaction.

## 2026-08-24: Supported acceptance journeys cannot disappear on missing fixture input

The first-Organization onboarding journey remains supported behavior and is not obsolete after the
General Sales milestones. Its fresh Auth-only identity is launcher-owned local test infrastructure:
the secure acceptance launcher provisions it before Chromium starts and performs targeted cleanup
before and after the matrix. The browser process receives only the disposable identity and never the
service-role key.

Missing launcher input is therefore a failed acceptance contract, not a reason to skip the journey.
The real login, invalid-timezone rejection, atomic Organization creation, healthy-dashboard
semantics, settings discovery, and confirmed-timezone assertions remain authoritative and unmocked.

## 2026-08-24: Opportunity attention is authoritative, exact, and version-shared

Managed Opportunity attention is a PostgreSQL projection over current active General Opportunities,
not a browser join or a copy of Lead follow-up. New Opportunities are Human Action Required;
Qualified, Proposal, and Decision Opportunities are Sales Action Required. Client-local due status
comes only from the authoritative next-action timestamp and confirmed Client timezone. Won and Lost
are terminal history and do not generate active attention.

Provider visibility requires current provider Organization and Membership, active relationship and
individual assignment, Sales on both scope sets, permitted effective role, archived execution
lineage, and underlying owner visibility. Salespeople see only their own assigned work. Missing Sales
scope is explicitly non-applicable. Invalid timezone, stranded owner, truncation, or queue failure
prevents a complete or healthy claim. Cross-client cards omit estimated value regardless of role.

The same actor-bound Opportunity key is used for Portfolio entry and focused reads. Entry locks and
revalidates authority and current action before selecting the managed Client; forged, stale,
cross-actor, terminal, and revoked references leave provider context unchanged. Converted Lead
correlation relies only on exact source lineage. The converted Lead leaves active Lead attention and
the exact Opportunity remains; unrelated work is unaffected.

Focused detail, stage transitions, and owner/action/due/Service/value edits share one aggregate
version. Detail edits replace Service interests only inside the guarded transaction and append a
complete immutable result snapshot. Exact replay returns the established result, changed replay
conflicts, and stage/detail races produce one winner. Client 360 reads only exact Client-linked
Opportunities; no fuzzy name association is accepted. Estimated value is labeled as non-realized
commercial evidence and remains role-projected.

## 2026-08-25: Won requires an explicit atomic Client decision

A Decision-stage General Sales Opportunity reaches Won only through the dedicated Client-linkage
command. The operator explicitly confirms the already-linked Client, selects another authorized
active Client for a prospect, or creates a separate Client. Atlas never auto-selects, auto-creates,
fuzzy-ranks, or merges Client identities. The generic stage command is blocked at the database
mutation guard even if called outside the application.

Duplicate advice uses only deterministic normalized name and exact supported email/phone evidence
that the current actor may inspect. It is bounded, never declares a correct match, and is rechecked
under the Won transaction. A separate Client after a warning requires explicit immutable decision
evidence. Exact normalized-name collisions remain prohibited by the canonical Client uniqueness
contract.

The Won command locks and revalidates the Opportunity revision, Decision stage, owner, Service
interests, selected Organization, direct or delegated Sales authority, and selected Client. Managed
new-Client creation also requires delegated Client Core authority because it composes the canonical
Client and Contact commands. Client creation, safe converted-Lead contact carry-forward, exact
Lead/Opportunity/Client linkage, terminal Opportunity event, and operation evidence commit or roll
back together. No Service Delivery, billing, Direct Mail, Artwork, or production state is implied.

## 2026-08-25: Won Client linkage acceptance follows authoritative postconditions

The managed-service Chromium journey uses the real application actions and verifies durable
PostgreSQL stage, version, linkage, and side-effect postconditions before reacquiring refreshed UI
locators. This avoids treating transient client-local Server Action messages as authority while
still exercising the actual browser forms. Fixture cleanup is restricted to fixed fictional IDs,
names, and exact lineage and verifies zero residue after both failed and successful runs.

## 2026-08-25: Post-Won Service onboarding requires two explicit decisions

A Won Opportunity does not activate delivery. Service interests are suggestions only, so the
operator must record one immutable `no_onboarding` or `services_confirmed` decision. Confirmed
Services are explicit same-Organization active selections with snapshot evidence. The decision
creates no Client Service, obligation, Request, Task, billing, Direct Mail, Artwork, or production
state. A complete `no_onboarding` decision is a healthy terminal outcome, not missing work.

Each confirmed Service then requires a separate handoff with current Sales and Service Delivery
authority, an active Playbook version, an eligible Owner or Administrator, and a valid Client-local
first date. The command derives the Client only from immutable Won linkage, composes the accepted
Playbook application, and stores exact Opportunity, decision, Service, Playbook, application, and
Client Service lineage. Exact replay returns the established result; changed replay, stale versions,
scope revocation, duplicate handoff, and existing-current-Service conflicts fail without loser
evidence or partial operational residue.

Machine-generated `atlas.playbook` Request source references use deterministic chunked SHA-256
lineage. Operation fingerprints retain their established 64-character digest, while source
references cannot contain a long numeric run that the user-text sensitive-data guard could mistake
for a payment-card number. User-authored Request validation and safe error redaction are unchanged.

## 2026-08-25: Won-sale attention and lineage are authoritative projections

Managed Portfolio must read Won-sale onboarding from provider-root authority rather than call a
Client-context RPC without selecting that Client. `get_provider_won_sale_onboarding_portfolio`
derives current provider relationship, individual assignment, Sales scope, and per-row Service
Delivery detail authority. Its opaque entry command revalidates the item before selecting the exact
managed Client. Dashboard continues to use the selected-Organization projection, and Client 360
uses a separate bounded sales-to-Service lineage projection. Browser joins do not establish
authority or completeness.

When a confirmed sold Service already has the exact active Client Service, an operator may
explicitly link the sale to that relationship. The linkage is immutable evidence, not an update to
the Client Service: existing Playbook, owner, dates, obligations, Requests, and history remain
unchanged. Link and Playbook-handoff paths are mutually exclusive, serialize on the Opportunity,
and preserve exact replay before stale comparison. Competing attempts leave one accepted resolution
and no loser event, operation, or operational residue.

No-attention, not-applicable, and incomplete are distinct contracts. Complete no-onboarding and
fully resolved Service outcomes clear attention. Missing delegated Sales authority is not
applicable. Missing Service Delivery scope produces only a coarse blocker. Truncation, invalid or
revoked authority, rejected reads, and source outages are incomplete or unavailable and cannot
produce a healthy empty claim. Local Chromium fixtures use namespaced Owner inputs and bounded
Organization cleanup, including explicit deletion and zero-residue verification for immutable
existing-Service linkage evidence.

## 2026-08-26: Client reports use exact lineage and scope-projected evidence

Client Service Reports extend the accepted immutable delivery snapshot rather than create a second
report aggregate. A Lead belongs to a Client report only through exact managed-Lead source lineage
to an Opportunity with immutable Won Client linkage. Name, email, and Organization-wide matching
are never attribution. Opportunity metrics describe the Client-linked cohort created inside the
Client-local report window and its current exact stage distribution. They are operational counts,
not conversion, attribution, revenue, ROI, or website-performance claims.

Won-sale onboarding evidence derives from immutable Won linkage, onboarding decision, confirmed
Service, Playbook handoff, and existing-Service linkage records. Missing Sales scope is
non-applicable and all Sales details are null; it does not block finalization. Missing Service
Delivery scope is applicable but incomplete, nulls legacy delivery, Request, Playbook, and
onboarding evidence, and blocks finalization. Finalized provider reads also redact unsupported
evidence and free-text narrative under current scope. Direct Client Owner/Administrator readers
retain the accepted client-visible immutable snapshot.

PostgreSQL constraints enforce exact stage keys, count arithmetic, applicability, and nullability.
Finalization locks the report and every evaluated source family before re-derivation, then persists
one snapshot, event, operation result, and replay payload. Exact replay precedes stale comparison;
changed replay conflicts; concurrent distinct operations produce one winner and zero loser residue.
Legacy snapshots remain readable through safe non-applicable defaults and are never rewritten.

## 2026-08-26: Browser acceptance targets semantic context, not globally unique copy

Additive client-facing navigation can legitimately repeat a destination label, and report lineage
can legitimately repeat one date across Won, decision, and first-delivery evidence. Chromium
acceptance scopes interactions to the intended semantic region and uses exact text only for the
specific value being proved. It does not use positional selectors, arbitrary sleeps, weakened
counts, or hidden implementation identifiers to recover strictness.

The accepted baseline is one clean committed-content run through all 22 Chromium journeys with one
worker, zero skips, and successful bounded cleanup. Nonfatal development-stream diagnostics do not
override browser and database outcomes, but any diagnostic that causes a failed assertion remains a
stabilization defect rather than an accepted warning.

## 2026-08-26: Client Home Sales and onboarding are bounded source projections

Client Home evaluates Sales, onboarding, Requests, delivery, and reports independently. Each source
reports exactly `complete`, `incomplete`, `non_applicable`, `truncated`, or `unavailable`; only a
complete or non-applicable set without truncation can support a global all-clear. The strict
application parser validates state-specific nullability, timezone, truncation, reason, and section
contracts rather than filling missing evidence with zero.

Sales evidence is aggregate-only and uses Client-local calendar windows. Lead state and open
Opportunity state are current operational counts; Won and Lost recency use immutable Opportunity
events rather than mutable aggregate timestamps. The Client projection never exposes Lead,
Opportunity, contact, operator, note, value, or attribution identity and provides no Sales
destination.

Onboarding evidence requires exact immutable Won Client linkage and explicit sold-Service decisions.
Awaiting decisions, pending Playbook handoffs, existing-Service linkage, activated Services, and
first delivery are derived from accepted lineage. Sales plus Service Delivery authority is required
for complete detail; partial authority is incomplete, and absent authority is non-applicable. The
projection creates no operational state and provides no onboarding destination.

Existing Client Request and finalized-report actions retain actor-bound opaque destinations and
current-state revalidation. Restricted titles remain redacted. Database authority, exact replay,
stale rejection, pending and double-submit locks, and safe error redaction are unchanged.

## 2026-08-26: Trusted website intake uses source-derived authority and exact-byte Ed25519

Website Lead intake is a private integration boundary, not a public form endpoint. Platform-created
source registration determines the target Organization and optional Client, provider Organization,
managed relationship, and Sales assignment. Request payloads cannot select or override tenant or
routing authority. Source activation, current public-key checksum, Organization status, delegated
scope, membership, Profile, and assignment are revalidated inside the ingest transaction.

The sender signs `atlas-ed25519-v1`, source key, signed timestamp, and the exact raw request bytes.
Atlas verifies Ed25519 before parsing, applies a source-specific replay window and body limit, then
strictly normalizes and validates the payload. Signed JSON is not reserialized for verification.
Unknown and inactive sources remain indistinguishable; raw payloads, signatures, keys, internal
identifiers, service-role failures, and database details are not logged or returned.

Source plus submission identity is the only deduplication key. Exact normalized replay returns the
same opaque receipt and Lead; changed replay conflicts; concurrent exact attempts serialize to one
intake, event, and Lead. Fuzzy matching is deliberately excluded. Immutable intake evidence stores
the accepted source, Client, provider, relationship, assignment, system, site, form, key checksum,
request checksum, normalized payload, and timestamps. Intake creates no Opportunity, Client, Client
Service, obligation, Request, Task, billing, Direct Mail, Artwork, or production state.

## 2026-08-26: Sites Studio delivery is an at-least-once durable outbox contract

Sites Studio remains a separate product, repository, database, and deployment. Atlas publishes a
versioned sender contract and public-key-only verification vectors; it does not share a database,
service-role credential, private signing key, or tenant-selection input. Atlas platform provisioning
binds source identity, public key, target Organization, optional Client, accepted site/form, routing,
replay window, and body limit before any delivery.

The sender persists the form submission and one outbox item transactionally. Source-scoped
submission identity, semantic payload, and exact raw body remain stable; each retry signs those same
body bytes with a current timestamp. Delivery is at least once, and only accepted or exact-replay
responses are terminal success. Ambiguous transport failures and retriable status classes keep the
same identity. Changed replay is a terminal conflict and must never be repaired by mutating the
payload or silently minting a replacement identity.

Delivery states and failures are durable and operator-visible. Queue views use safe references,
bounded status categories, attempt timing, and remediation classes without logging or exposing
contact content, exact bodies, signing material, integration headers, internal identifiers, or
database details. Sites Studio still owns consent presentation, CAPTCHA, abuse prevention, source
throttling, secret custody, worker leasing, backoff, and delivery operations; this contract does not
claim those capabilities are implemented.

## 2026-08-26: Managed Sales first-use is a read-only evidence path

Managed Sales launch guidance resolves the authenticated user's current selected managed Client and
exact active Sales assignment in PostgreSQL. Salespeople receive only their assigned Lead and
Opportunity lineage; Sales Managers and Administrators receive relationship-scoped evidence. The
projection stores no checklist, creates no Lead or other business record, and cannot substitute for
the existing mutation, replay, stale-version, pending-lock, or error-redaction contracts.

Readiness is deliberately coarse: current Sales scope, an eligible owner, manual intake capability,
trusted website source provisioning, and whether Service Delivery scope is present for later work.
Trusted-source readiness revalidates source, relationship, assignment, memberships, Profile, and
scope but returns no source key, routing identifier, contact payload, or configuration detail.

The seven launch milestones use accepted Lead receipt, contact, qualification, exact conversion,
Won Client linkage, explicit onboarding decision, and handoff evidence. A no-onboarding decision or
a confirmed sold Service fully resolved to an existing active Client Service makes handoff honestly
not applicable and completes the path. Missing Service Delivery scope remains a visible future
blocker rather than granting authority or falsely marking the source unavailable.

Destinations are limited to the in-page Lead intake form and current actor-bound opaque Lead or
Opportunity keys. The application validates the exact response shape, monotonic milestone ordering,
step-to-destination consistency, handoff/decision consistency, and complete-state null destinations.
Any rejected, malformed, stale-authority, or unavailable projection fails closed at the existing
coarsened not-found route boundary.

## 2026-08-28: Controlled pilot readiness is derived and environment-specific

Controlled pilot readiness is a stable PostgreSQL projection, never a maintained checklist.
Platform capability is resolved from the authenticated actor before any row is returned. Each
latest managed-Client provisioning produces nine fixed facts from current Organization, module,
relationship, operator, invitation, Membership, Profile, entitlement, Service, Playbook, Sales,
trusted-source, accepted-intake, source-health, and Reporting evidence. Selected modules determine
which optional facts are required; Atlas Core, managed authority, and accepted Owner access are
always required.

Local readiness means every required fact is currently satisfied. A local signed Website intake is
current only when it follows any latest recorded safe source failure. Hosted preview remains
`not_established`, and production remains `configuration_incomplete`, because no authoritative
deployment, secret, scheduler, monitoring, domain, hosting, or sender evidence exists in Atlas.
Local success cannot promote either environment.

Output contains only safe text and actor-bound `cpr1_` keys. The application requires an exact row
and fact shape, rejects UUIDs and unexpected destinations, and checks that a ready aggregate has no
blocked facts. Repair destinations preserve authority context: platform setup remains in Managed
Clients, while Client operational work begins in the provider Portfolio before delegated entry.
No readiness fact grants authority, mutates business state, or changes replay, stale-version,
pending-lock, or error-redaction behavior.

## 2026-08-28: The controlled pilot is one bounded multi-identity acceptance fixture

Controlled-pilot acceptance extends the existing managed-service control-plane journey instead of
creating a parallel synthetic workflow. The fixture begins with four fixed fictional Auth identities,
one provider Organization, one unrelated Organization, and one explicit platform provisioner. Every
pilot boundary that an operator or Client must perform uses the real browser UI or signed public
intake endpoint; bounded database setup is limited to deterministic local catalog prerequisites and
verification.

The provisioned Client Organization is discovered only through immutable provisioning lineage.
Interrupted-run recovery and teardown use that exact lineage plus fixed actor/provisioner IDs, then
delete only records owned by the discovered Organization and exact fictional users. Ambiguous
lineage stops cleanup. Name wildcards and broad deletion are forbidden, and teardown fails unless
Auth, Organization, source, invitation, provisioning, and related operation evidence is absent.

Local acceptance requires separate provider, operator, unauthorized operator, and Client Owner
sessions; truthful manual invitation delivery; signed Website intake with exact replay and changed-
replay conflict; full Lead-to-Service and Client collaboration evidence; finalized reporting;
derived local readiness; no raw identifiers rendered in page text or safe errors; and immediate
revocation with preserved history. Previously accepted
two-session invitation and source harnesses remain the concurrency authority. Local readiness does
not establish hosted-preview or production readiness.

## 2026-08-28: Client action notifications are event-derived awareness, not workflow truth

Client Action Notifications V1 derives current awareness from exact immutable Client Request and
Client Service Report events. It does not persist a notification aggregate, copy Command Center
urgency, or alter Request and Report lifecycle authority. Request notices exist only while their
source aggregate remains in the corresponding current action state. Report notices use only the
event matching the latest report revision. Exact source event, family, recipient, and actor-bound
opaque keys provide deterministic correlation and prevent duplicate notices.

Recipients are direct active Client Owners/Administrators or the exact currently authorized
provider operator assignment for a received Request. Selected Organization, Profile, Membership,
relationship, assignment, delegated scope, effective role, source state, and source event are
revalidated and locked before transition or entry. Provider entry changes managed context only
inside the guarded server command. The browser cannot select tenant, recipient, role, source, or
destination authority, and receives no destination metadata until the server resolves entry.

Only recipient awareness persists: a monotonic read receipt, terminal dismissal, immutable receipt
events, and exact operation replay evidence. Exact replay returns the established result, changed
replay conflicts, stale versions fail, and competing transitions produce one winner without loser
residue. Read and dismissal never complete work. Current source-state locking linearizes receipt
changes with terminal Request or Report changes and rejects stale awareness without evidence.

Issued time is immutable UTC event evidence. V1 assigns no urgency because Client-local due and
overdue truth already belongs to authoritative Command Center projections. Fixed copy omits Request
titles, notes, contacts, financials, source identifiers, correlation keys, and provider internals.
Restricted Request sensitivity therefore cannot leak through notification presentation. Empty or
dismissed awareness is not a healthy/all-clear claim.

Atlas has not sent email or SMS. Any future external channel requires a separately approved durable
provider contract covering consent, addressing, outbox attempts, idempotency, provider correlation,
suppression, safe payloads, receipt semantics, retry/failure visibility, and truthful delivery
claims. In-app read/dismiss evidence must not be reused as provider delivery evidence.

## 2026-08-28: Hosted-preview readiness is server-derived and cannot establish production

Hosted-preview readiness is evaluated only in server runtime from an explicit environment class,
canonical origins, configured key presence and separation, exact verified Auth callback, trusted
intake mode, in-app-only notification mode, private access, TLS, monitoring, recovery policy,
incident ownership, and immutable deployment revision metadata. The configured release revision
must exactly match the provider deployment revision. Repository configuration alone cannot
self-attest provider state.

Database compatibility is one fixed service-role-only security-definer projection. It proves exact
release and schema identifiers and required capability presence without tenant rows, credentials,
URLs, internal identifiers, or a production claim. Missing, malformed, unavailable, overstated, or
unexpected evidence fails closed. Anonymous and authenticated callers cannot execute the function.

The public health boundary is deliberately coarse and no-store. It reports only ready or
unavailable, fixed release and environment classes, in-app-only delivery, and
`productionReady=false`; check-level detail and provider/database errors never cross the boundary.
Local readiness, local pilot acceptance, and a successful build do not establish hosted preview.
Hosted preview requires independent provider access and a complete fictional hosted rehearsal;
production is a separate decision and remains incomplete.
