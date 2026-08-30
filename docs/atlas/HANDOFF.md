# Atlas Handoff

Keep this file current at milestone boundaries. It is a concise resume point, not a
transcript or duplicate changelog.

## Current state

- Active branch: `release/controlled-pilot-preview-v1` in the dedicated
  `atlas-controlled-pilot-preview` worktree.
- Starting baseline: `38695f357ed278fd58366369cf4daf96f462b97a`.
- Accepted application candidate: `b7f34a141bf166774c5d7debc9812b1bb900ec06`.
- Exact accepted deployment: `https://atlas-controlled-pilot-preview-4d9u30wju.vercel.app`.
- Stable private alias: `https://atlas-controlled-pilot-preview-pilot.vercel.app`.
- Hosted release result: private deployment ready, migrations exact through `202609120001`, full
  protected fictional Chromium pilot passed, bounded prior-commit rollback passed, and independent
  database/Auth/Storage residue is `0|0|0|0|0|0`.
- Full committed-content validation: ESLint, TypeScript, 191 Vitest files with 3,969 tests,
  production build, zero-vulnerability audit, clean reset, 85 pgTAP files with 6,918 assertions,
  all 18 concurrency harnesses, and local Chromium 23/23 in 7.7 minutes.
- Release recommendation: `GO WITH EXPLICIT CONDITIONS` for one carefully selected real Client in
  the private preview; production remains explicitly incomplete.
- Temporary Vercel acceptance and rollback bypass secrets were removed and proved revoked. The
  stable alias remained on the accepted deployment throughout rollback rehearsal.
- No push, production deployment, production infrastructure change, or Sites Studio modification
  was performed.
- Next milestone: observed single-Client pilot followed by production-readiness work for
  Client-friendly private access, durable recovery, external monitoring, notification delivery,
  and current Supabase key support.

### Superseded hosted-preparation record

- Active branch: `release/controlled-pilot-preview-v1` in the dedicated
  `atlas-controlled-pilot-preview` worktree.
- Hosted deployment target remains the exact release candidate
  `9f5d593f6172e13e58b16e1dc7d36494d5beb4de`.
- Hosted-preview execution automation: completed by the operator-automation commit containing this
  handoff. It adds fail-closed preflight, environment inventory, exact-commit Preview deployment,
  remote migration, coarse health, redacted evidence, and prior-commit Preview rollback commands.
- The subsequent Windows CLI-launch repair invokes npm/npx JavaScript entrypoints directly so Node
  24 never shells provider arguments through `.cmd` shims.
- Local release baseline is green: ESLint, TypeScript, 189 Vitest files with 3,947 tests, production
  build, zero-vulnerability audit, clean reset, 85 pgTAP files with 6,918 assertions, all 18
  concurrency harnesses, and Chromium 23/23 with disposable cleanup.
- Remote provider authentication, project selection, deployment, hosted pilot, and rollback remain
  unclaimed until the provider status gate is evaluated after this commit.

- Active branch: `release/controlled-pilot-preview-v1` in the dedicated
  `atlas-controlled-pilot-preview` worktree.
- Starting baseline: `38695f357ed278fd58366369cf4daf96f462b97a`.
- Hosted-preview release package: `20d69b6 chore: prepare controlled pilot preview release`.
- Acceptance cleanup repair: `09a3215 test: enforce complete linkage fixture cleanup`.
- Current milestone: Controlled Pilot Hosted-Preview Release Preparation V1, completed by the
  documentation commit containing this handoff.
- Release recommendation: `NO-GO UNTIL SPECIFIC BLOCKERS ARE RESOLVED`.
- Next operational step: authorize a dedicated private host and nonproduction Supabase project,
  configure the redacted environment contract, and rerun the complete fictional pilot there.
- Push and deployment status: neither is authorized or performed.

The repository now provides server-only readiness evaluation, a service-role-only fixed schema
contract, a coarse no-store health route, exact deployment-revision binding, and a concise operator
runbook and release packet. Hosted preview and production remain explicitly incomplete. No host,
remote project, credentials, domain/TLS, Auth allow-list, monitoring, recovery policy, incident
owner, or deployment authorization was available, so no remote action or hosted pilot was claimed.

Committed-content validation passes ESLint, standalone TypeScript, 189 Vitest files with 3,947
tests, production build, zero-vulnerability audit, clean reset, 85 pgTAP files with 6,918 assertions,
all 18 concurrency harnesses, and Chromium 23/23 in 5.6 minutes. Runtime health is proven as exact
HTTP 200/503 under live and safely unavailable local schema access. Independent Auth, Organization,
notification receipt/event/operation, and Storage residue is `0|0|0|0|0|0`.

- Active branch: `feature/controlled-pilot-operations` in the dedicated
  `atlas-controlled-pilot` worktree.
- Sprint baseline: `525d1df417dc51dc050237a49cfc9d1cd4b7ae7e`.
- Managed Client Provisioning V1: `0d3782f feat: add managed client provisioning`.
- Initial Client Access Invitations V1: `93d6f8a feat: add initial client access invitations`.
- Trusted Website Source Provisioning V1: `237d7ee feat: add trusted website source provisioning`.
- Controlled Pilot Readiness V1: `3a3cc45 feat: add controlled pilot readiness`.
- Full Controlled Pilot Acceptance V1: `1401557 test: prove controlled Atlas pilot`.
- Current milestone: Client Action Notifications V1, completed by the implementation and
  documentation commit containing this handoff.
- Next operational step: provision and authorize hosted preview, then rerun the accepted pilot
  before inviting a real Client.
- Push status: no push is authorized by this sprint.

Client Action Notifications V1 derives three current recipient-safe awareness families from exact
immutable Request and Report events. It persists only read/dismiss receipts, immutable receipt
events, and exact-operation evidence; Command Center and source aggregates remain authoritative.
Recipient authority, source currency, task sensitivity, and managed context are revalidated and
locked before transitions or server-resolved destination entry. Copy and client payloads exclude
restricted details, internal identifiers, and destination metadata. Empty means no visible
awareness, not workflow health. Atlas sends no email or SMS and claims none.

Validation passes ESLint, standalone TypeScript, all 187 Vitest files with 3,928 tests, production
build, zero-vulnerability audit, a clean reset, all 84 pgTAP files with 6,911 assertions, all 18
concurrency harnesses, and Chromium 23/23 in 4.8 minutes. Focused coverage is 83 application tests
plus 167 database assertions. Independent Auth, Organization, receipt, receipt-event, operation,
and Storage residue is `0|0|0|0|0|0`. Hosted preview and production remain human-gated.

- Active branch: `feature/controlled-pilot-operations` in the dedicated
  `atlas-controlled-pilot` worktree.
- Sprint baseline: `525d1df417dc51dc050237a49cfc9d1cd4b7ae7e`.
- Managed Client Provisioning V1: `0d3782f feat: add managed client provisioning`.
- Current milestone: Initial Client Access Invitations V1, completed by the implementation and
  documentation commit containing this handoff.
- Next milestone: Trusted Website Source Provisioning V1.
- Push status: no push is authorized by this sprint.

Initial Client access now issues the prepared Owner or optional initial Administrator through a
fixed Organization/role/email contract. The database generates the one-time secret, stores only its
checksum, returns the manual-delivery path once, and retains immutable issue/revoke/accept and exact-
operation evidence. Acceptance revalidates authenticated email, active Organization, role, expiry,
version, and Membership/Profile conflicts before atomically entering Client Home. Atlas sends no
email and claims none.

Validation passed ESLint, standalone TypeScript, all 178 Vitest files with 3,872 tests, production
build, zero-vulnerability audit, a clean local Supabase reset, all 82 pgTAP files with 6,791
assertions, all 15 concurrency commands, and Chromium 23/23 in 6.1 minutes. The invitation-focused
database suite has 70 assertions; its two-session harness produced one winner and one exact replay.
Final acceptance Auth, Organization, and Artwork Storage residue was `0|0|0`.

- Active branch: `feature/controlled-pilot-operations` in the dedicated
  `atlas-controlled-pilot` worktree.
- Sprint baseline: `525d1df417dc51dc050237a49cfc9d1cd4b7ae7e`.
- Current milestone: Managed Client Provisioning V1, completed by the implementation and
  documentation commit containing this handoff.
- Next milestone: Initial Client Owner Invitation and Acceptance V1.
- Push status: no push is authorized by this sprint.

Managed Client Provisioning V1 adds an individual platform capability distinct from Organization
role and one atomic PostgreSQL command for create-or-select, explicit IANA timezone confirmation,
general module evidence, bounded managed relationship, first individual assignment, and normalized
initial Owner preparation. Direct Mail remains disabled and structurally absent. Exact replay,
changed replay, stale selection, scope escalation, terminal capability revocation, concurrency, safe
presentation, and exact cleanup are covered. See `CONTROLLED_PILOT_BLOCKER_AUDIT.md` for the starting
path, work found complete, and remaining sequence.

Validation passed ESLint, TypeScript, all 174 Vitest files with 3,852 tests, production build,
zero-vulnerability audit, a clean reset, all 81 pgTAP files with 6,721 assertions, all 14 concurrency
commands, and Chromium 23/23 in 6.7 minutes. Focused coverage includes 34 Vitest tests and 53 pgTAP
assertions. Final Auth, Organization, and Artwork Storage fixture residue was `0|0|0`.

- Active branch: `feature/sales-visibility-and-web-intake` in the dedicated
  `atlas-managed-service-platform` worktree.
- Sprint baseline: `c6dccea75df816b71d3df6eb0f7414621242f339`.
- Acceptance repair: `de6c9fd fix: restore complete Chromium acceptance`.
- Won Opportunity Client Linkage V1: `8cbe86b feat: link won opportunities to clients`.
- Won Opportunity linkage acceptance: `8620ed8 test: complete won opportunity linkage acceptance`.
- Won-Sale attention milestone: `1e1a14c feat: surface won-sale onboarding operations`.
- Sales/reporting milestone: `ce805f1 feat: add sales evidence to client reporting`.
- Browser stabilization: `c559c64 fix: stabilize complete Atlas browser acceptance`.
- Chromium baseline documentation: `43c1f0d docs: record complete Chromium baseline`.
- Client Home milestone: `ce999a1 feat: add sales and onboarding to client home`.
- Trusted intake milestone: `33fbadb feat: add trusted website lead intake`.
- Sites Studio contract milestone: `69d50be docs: define Sites Studio lead delivery contract`.
- Current milestone: Managed Sales First-Use V1, completed by the implementation and documentation
  commit containing this handoff.
- Next milestone: implement the committed durable sender/outbox contract in a separately authorized
  Sites Studio repository sprint.
- Push status: no push is authorized by this sprint.

Managed Sales First-Use now derives five readiness facts and a seven-milestone launch path from the
current selected managed Client, exact delegated Sales assignment, trusted-source configuration,
and accepted Lead-to-Service evidence. It stores no checklist state, performs no mutation, exposes
no raw identifiers or contact content, and routes only to the local Lead form or actor-bound opaque
Lead and Opportunity destinations. No-onboarding and fully resolved existing-Service decisions are
truthful completed outcomes.

Validation passed 171 Vitest files with 3,830 tests, all 80 pgTAP files with 6,668 assertions, all 13
concurrency commands, ESLint, standalone TypeScript, production build, zero-vulnerability audit,
three clean database resets, and complete Chromium 23/23 in 7.6 minutes. The managed-service journey
proved 0/7 through 7/7, and the final Auth/database/Storage residue query returned
`0|0|0|0|0|0`.

- Active branch: `feature/sales-visibility-and-web-intake` in the dedicated
  `atlas-managed-service-platform` worktree.
- Sprint baseline: `4133bfb8d7eadc043361c464e7b6629f76697f43`.
- Collaboration destinations: `e1b5532 feat: add client collaboration destinations`.
- Managed Lead Portfolio milestone: `f892327 feat: add managed lead portfolio attention`.
- Current milestone: Managed Lead Detail and Attempt Timeline V1, completed by the commit containing
  this handoff.
- Next milestone: resolve the general Sales Opportunity and lead-to-Service lineage product
  decisions; Sites Studio ingestion remains contract-blocked.

- Branch: `feature/managed-service-operations` in the dedicated
  `atlas-managed-service-platform` worktree.
- Accepted predecessor: `ece2130 feat: link renewal opportunities to reservations`.
- Renewal milestone: `b55d8e4 feat: add renewal candidate workflow`.
- Service milestone: `053a178 feat: complete client service operations acceptance`.
- Browser baseline: `af87b62 fix: restore full Atlas browser acceptance`.
- Onboarding milestone: `f28c516 feat: harden organization onboarding`.
- Renewal linkage milestone: `ece2130 feat: link renewal opportunities to reservations`.
- Membership boundary milestone: `3bd85db feat: harden membership read boundary`.
- Reservation concurrency milestone: `29587be fix: align reservation concurrency acceptance`.
- Clean-baseline repair: `3c34b86 fix: restore clean Atlas validation`.
- Clean-checkout acceptance repair: `7cfadea fix: make clean acceptance deterministic`.
- Private Direct Mail milestone: `85b5666 feat: add private Direct Mail entitlement`.
- Managed Service Control Plane baseline: `1a80789 feat: add managed service control plane`.
- Dependency security remediation: `31ab4b9 fix: remediate Atlas dependency vulnerabilities`.
- Managed Client Portfolio milestone: `a15aaac feat: add managed client portfolio command center`.
- Current milestone: Chromium acceptance stabilization, completed by the commit containing this
  handoff.
- Push status: no push is authorized by the active milestone.

## Protected pre-existing work

The original `feature/client-operations` worktree still contains these unrelated dirty paths. They
are absent from this isolated continuation worktree and must remain unstaged and unmodified:

- `scripts/concurrency-harness.mjs`
- `supabase/migrations/202608150001_community_connect_adapter_foundation.sql`
- `supabase/tests/community_connect_adapter_foundation_test.sql`

Always re-inspect `git status`; this list does not make other unexpected changes safe to
absorb. Use explicit staging and verify protected work remains outside milestone diffs.

## Resume protocol

1. Read `AGENTS.md`, this handoff, the active milestone, and relevant canonical domain docs.
2. Inspect branch, HEAD, worktrees, status, and recent commits before assigning file ownership.
3. Audit existing authoritative attention data and tests before proposing schema.
4. Continue through review, adversarial testing, full validation, and one scoped local commit.
5. Update this handoff with the accepted commit, remaining risks, protected work, and next milestone.

Do not treat a stale handoff statement as stronger evidence than repository state.

## Remaining contract work

Sales and Onboarding Evidence in Client Reporting V1 is complete. Immutable report snapshots now
persist exact Client-linked Sales and onboarding aggregates without value, revenue, ROI,
attribution, or website-performance claims. Opportunity stage distribution describes the current
state of the Client-linked cohort created in the Client-local report window. Missing Sales is
non-applicable and nonblocking. Missing Service Delivery redacts Playbook, delivery, Request,
onboarding, and finalized narrative evidence and blocks new finalization.

The reporting concurrency harness is now a committed package command and proves one finalization
winner, stale loser, exact replay, persisted source evidence, zero loser residue, and bounded cleanup.
Client Home Sales and Onboarding V1 is complete. Its exact source-state vocabulary prevents false
healthy claims, Sales remains aggregate-only and Client-local, terminal outcomes use immutable
Opportunity events, and onboarding follows exact Won Client and sold-Service lineage. The next
milestone is Trusted Website Lead Intake V1; the website body must never select tenant authority.

Managed Lead Detail and Attempt Timeline V1 provides one exact actor-bound detail route from both
the managed lead queue and provider Portfolio. PostgreSQL revalidates selected Organization and
current delegated Sales authority; direct Client access is Owner/Admin-only. The bounded timeline is
derived from immutable attempts, uses Client-local timestamps, and reports truncation or invalid
timezone as incomplete. Client output removes provider notes, attempt summaries, and individual
operator attribution. No stable trusted-source submission identity exists, so manual leads may
coexist and only the accepted operation-level exact replay contract applies.

Managed Lead Portfolio Attention V1 derives provider-context Sales attention across current
assignments. Every new lead remains visible, while first-contact overdue, follow-up upcoming or
overdue, and qualified Sales action are constrained categories over authoritative lead state.
Invalid Client timezone, truncation, stranded assignee authority, or a failed source prevents healthy
semantics. Direct Client actors are denied and non-Sales managed operators receive explicit
non-applicability. Cards omit contact and context data and enter the exact managed Client through an
actor-bound opaque lead key.

The existing Direct Mail Opportunity aggregate remains structurally incompatible with general
managed Sales because it requires Advertiser and postcard commercial lineage. Product decisions are
still required for the general Opportunity aggregate, conversion stage, Client/service lineage,
assignment, value/currency, and duplicate-Client behavior. Client Service Reporting lead evidence is
also parked because leads have no `client_service_id` lineage; repeating Organization-wide totals on
each Service report would be misleading. Sites Studio still has no accepted signed, versioned,
replay-safe cross-product intake event contract. Do not invent any of these boundaries.

The complete accepted Chromium matrix passes in one run from the repaired Portfolio baseline:
`npm.cmd run test:acceptance` completed all 17 journeys in 4.1 minutes and the launcher completed
its disposable fixture cleanup. The original full run exposed two orchestration defects rather
than authority failures. The controlled receipt-clearance form could accept browser input before
React hydration and then restore its empty server-rendered state; its controls now remain disabled
until React owns them. Portfolio acceptance now treats separate overdue and upcoming recurring
work as legitimate distinct cards, explicitly filters overdue work before exact entry, and avoids
assuming human labels are globally unique. Artwork version acceptance waits for the real command
response and then verifies authoritative reloaded state instead of depending on transient success
text across a refresh boundary.

Stabilization validation passed the focused receipt-clearance suite with 12 tests, all 119 Vitest
files with 3,291 tests, ESLint, TypeScript, both repaired Chromium journeys, the complete 17-journey
Chromium matrix, disposable fixture cleanup, and `git diff --check`. No database contract or
authority behavior changed. The next implementation milestone is Client Requests and Approvals V1
as a distinct authoritative aggregate, without making attachments a prerequisite.

Client Core is now independent from optional Service Delivery. Authorized roles retain Client
identity and ownership, Contacts, Locations, Client-linked Tasks, and Core Client 360 when
`client_operations` is false or absent. Service Catalog, Client Services, obligations, occurrences,
onboarding, attention, service-linked Tasks, and Service URLs remain fail closed. Client 360 emits
null unavailable Service facts rather than zero, and Direct Mail stays independently entitled.

Validation passed 112 Vitest files with 3,178 tests, ESLint, TypeScript, production build, all 60
pgTAP files with 5,694 assertions, all five concurrency suites, the focused entitlement Chromium
journey, and diff checks. The full 16-journey run reached 13 passes before an unrelated Artwork
`datetime-local` failure caused two shared-fixture login cascades; focused reruns exposed a separate
existing Artwork status timing flake. No Artwork change was retained.

Guided Client Service onboarding now composes existing authoritative Client, Contact, Location,
Service Catalog, Client Service, Obligation, and Occurrence contracts in one per-Client path. Five
stages are recalculated from live Client 360 and delivery rows; no checklist state is persisted.
The guide exposes activation work but omits pause, end, and retirement controls, and preserves each
accepted action's role, replay, stale, pending-lock, and safe-error behavior. Invalid or inaccessible
routes fail closed. The focused Chromium journey proves blank-to-materialized setup, Command Center
discovery, Client 360 agreement, UUID absence, and complete isolated-tenant cleanup.

No database migration or new authority surface is part of this milestone. The next implementation
target is Organization-scoped Client Requests and approvals; external Client identity and portal
access remain out of scope until separately authorized.

Guided onboarding final validation passed 111 Vitest files with 3,171 tests, ESLint, TypeScript,
production build, all 60 pgTAP files with 5,694 assertions both before and after concurrency, all
five established concurrency gates, all 16 secure Chromium journeys, and `git diff --check`. The
dedicated post-suite residue query returned zero Organizations, Clients, Client Operations
entitlements, and Direct Mail entitlements for the onboarding fixture.

Private Direct Mail final validation passed a clean database reset, all 60 pgTAP files with 5,694
assertions, all 109 Vitest files with 3,161 tests, ESLint, TypeScript, production build, all five
established concurrency gates, all 15 Chromium journeys, and `git diff --check`. Artwork, renewal,
and Service Catalog concurrency cleanup now explicitly removes and verifies newer Client and
private-entitlement fixture rows even while triggers are disabled. The protected general harness
remains unchanged, and an authoritative post-harness query returned zero Organizations, Clients,
Client Operations entitlements, and Direct Mail entitlements.

The next milestone is guided Client onboarding and Service activation derived from Client 360 and
First-Use Readiness facts. Do not add persisted checklist state. A production operator interface
for Direct Mail provisioning remains intentionally absent and requires a separate security/product
contract.

The exact `40b075e` committed checkout was independently verified without the protected Community
files. Its authoritative database total is 59 pgTAP files and 5,674 assertions; the previously
reported 60/5,771 total included the protected 97-assertion Community test. ESLint, TypeScript, 108
Vitest files with 3,150 tests, production build, all five committed concurrency gates, and diff
checks passed. The first full Chromium run exposed a cold first-route timeout after 13 journeys
passed, not an Auth failure. The repaired smoke journey passed from cold state.

The acceptance launcher now removes only its local Owner/generated-onboarding identities, their
derived Organizations, Organization-scoped application rows, and Organization-prefixed Artwork
objects before and after every run. Auth deletion uses Supabase Admin rather than bypassing GoTrue
relationships. All 14 repaired Chromium journeys and 108 Vitest files with 3,152 tests pass. Zero
fixture users and Organizations remain, and all 5,674 pgTAP assertions pass immediately afterward
without reset.

Client Operations is an optional general customer-eligible module backed by platform-provisioned
Organization authority. Its current compatibility defaults and Service Delivery protections remain
accepted, but it must not be described as private 304-only intellectual property. Direct Mail is the
separate private capability and is the next implementation milestone.

Client 360 now leads each Client detail workspace with selected-Organization relationship and
Service delivery facts. Owner, Administrator, Sales Manager, and the assigned Salesperson receive
primary Contact/Location readiness plus current/Active Service, Active Obligation, and materialized
open Occurrence counts. Finance receives only accepted commercial Service counts; Designer,
external, cross-tenant, unassigned-Salesperson, and disabled-entitlement access fail closed. The
summary stores no duplicate state, emits no identifiers, and labels zero open Occurrences as a
materialization fact rather than health. The recurring-Service Chromium journey proves zero-to-two-
to-one live transitions.

Client 360 final validation passed 108 Vitest files with 3,150 tests, 60 pgTAP files with 5,771
assertions, ESLint, TypeScript, production build, all five established concurrency gates, all 14
accepted Chromium journeys, and `git diff --check`. The first full pgTAP attempt followed browser
acceptance and correctly exposed the launcher's known persistent Owner/first-run fixture risk; a
clean reset produced the authoritative all-green pgTAP result, and a final post-browser reset left
the local database on the complete migration baseline.

Client Operations now has explicit private Organization authority. Existing and new tenants are
enabled by default, while false or missing authority denies all public Client identity/resource and
Client Service/Obligation RPCs through their shared resolvers. Application roles cannot inspect or
mutate the private table; internal users receive only a selected-Organization boolean. Navigation,
direct Client routes, Service assignment destinations, Dashboard Service attention, and pilot
readiness align with that projection. Disabled access never produces a false complete-window
healthy claim. The next product milestone is a role-safe Client 360 operational summary.

The Service Catalog now gives every internal role its authoritative read projection and gives
Owner, Administrator, and Sales Manager only their permitted management controls. Browser-facing
catalog data and action results omit private Service Definition UUIDs. Mutations use immutable
Organization-scoped Service code plus rendered version; PostgreSQL resolves exact replay before
stale comparison and retains one event/operation pair per first success. Terminal retirement is
confirmed, and only Client Service management roles receive the assignment path. The accepted
browser journey creates, edits, activates, and assigns one catalog Service without duplicating the
downstream recurring Service Operations journey.

Compatibility risk: the protected Community Connect adapter and accepted legacy Service
architecture still require authenticated UUID-returning Service RPCs. The Service Catalog and its
Client assignment path no longer call or serialize those contracts, but universal database-surface
retirement requires a later coordinated migration that also updates the currently protected
Community work. Do not describe the legacy functions as stale-safe or browser-safe in the interim.

Controlled Pilot First-Use Readiness now derives five factual setup conditions from authoritative
selected-Organization data. Owner and Administrator receive actionable missing-step guidance;
other internal roles receive only coarse configured-or-administrator-required state, and external
roles fail closed. This contract is not persisted and does not redefine Command Center attention
health. Membership invitation, role mutation, removal/history, first-Administrator continuity,
and ownership transfer remain parked pending explicit product/security decisions.

Selected-Organization Context now keeps the role-safe current Organization name visible throughout
the workspace and exposes the accepted fixed chooser route through ordinary navigation. It adds no
browser authority: Organization choices remain internal-role-only opaque keys, PostgreSQL still
revalidates selection, and external roles never enter the shell. The real Membership-boundary
journey now switches from the Dashboard in both directions, observes the authoritative shell update,
proves UUID absence, and retains dynamic fixture cleanup.

Selected-context milestone validation passed 29 focused component/projection tests, all 103 Vitest
files with 3,120 tests, ESLint, TypeScript, production build, the focused Membership-boundary
journey, all 14 accepted Chromium journeys, and `git diff --check`. The change adds no migration or
database contract, so the immediately preceding clean committed 57-file/5,628-assertion pgTAP and
five-suite concurrency evidence remains the authoritative database baseline for this shell-only
milestone.

Completed Campaign history now produces a derived, role-scoped renewal signal and one deliberate
path to a new lineage-bound `renewal_due` Opportunity. Candidate state is not persisted, prior
Campaign/Placement history remains terminal, and receivables stay separate.

Repeat-sale reservation is now linked through the existing Campaign path. One eligible Opportunity
is preselected, several require explicit selection, and no eligible Opportunity preserves direct
reservation. PostgreSQL revalidates actor selection, role/assignment, Advertiser, Campaign, slot,
category, and Opportunity state under lock. Browser-facing selected Advertiser and continuation
Campaign context is opaque and resolved authoritatively server-side. Selected operations have
exact replay and an immutable private ledger; one active Placement per renewal Opportunity prevents duplicate evidence without changing general multi-slot sales. Unselected
Opportunities and all prior financial, Artwork, production, fulfillment, closeout, audit, and
operation evidence remain unchanged.

Client Service Operations now has real Chromium acceptance from recurring materialization through
Command Center completion evidence while the next due Occurrence remains visible. The milestone
also repairs the exact null active-handoff tuple in the hardened Service attention projection;
without that fix, a valid Occurrence with no Task handoff failed the whole Dashboard closed.

Management-scale status was audited and does not support a generic six-state taxonomy yet.
Human-required, blocked, and bounded upcoming evidence already exist; waiting-on-client and
automatically-handled claims lack authoritative responsibility/execution evidence. Do not infer
them.

Organization Onboarding Integrity now requires explicit PostgreSQL-validated IANA selection for
new Organizations. Legacy timezone values remain unchanged and unconfirmed unless existing audit
evidence matches; Owners and Administrators can confirm or update them through stale-safe settings.
Unconfirmed configuration emits one role-safe critical Command Center blocker and suppresses
healthy semantics. Auth-only login reaches first-run setup, and real Chromium acceptance covers
invalid selection, successful setup, health, settings discovery, and confirmation.

The full browser baseline is restored through the owned `npm run test:acceptance` launcher. The
prior Artwork popup failure was missing transient `SUPABASE_SERVICE_ROLE_KEY` injection into an
externally launched Next process, not an application or Storage-security regression. The key is
now obtained from local Supabase status, restricted to bootstrap/server environments, never given
to Playwright, and never printed or persisted. The accepted Chromium suite passes through first-run
Onboarding, Paid Sale,
Artwork, Production, Closeout, Renewal, and Client Service operations.

The controlled Pilot Readiness audit found Organization onboarding, atomic first Owner creation,
timezone confirmation, first Client creation, selected-Organization context, and local browser
bootstrap already complete. It found and repaired a higher-severity Membership read boundary:
application roles now have no direct Membership table access, selected context is caller-only,
Organization choices use opaque per-user keys, and Artwork attribution is role/lineage-bound.

Final Membership-boundary validation passed: clean Supabase reset; all 55 pgTAP files with 5,624
assertions; all 98 Vitest files with 3,062 tests; ESLint; TypeScript; production build; the dedicated
two-session Membership/Organization archive race; Artwork and Renewal concurrency; and all 12
secure Chromium journeys. The protected general concurrency harness still rejects the safe
`RESERVATION_CONCURRENT_STATE_CHANGE` loser from its Campaign-transition race because its unchanged
allowlist recognized only `RESERVATION_UNAVAILABLE`. Reservation Concurrency Alignment now maps
either PostgreSQL-selected transition/reservation transaction victim to the authoritative safe
token and accepts it only in the two exact reservation races. Slot reduction remains a one-winner
race. Campaign transition and reservation permit the valid reservation-first serialized outcome in
which both commit; every failing operation must return its exact scenario-safe token. Both
scenarios verify outcome-specific aggregate and evidence state, unchanged unrelated Opportunity
work, zero loser residue, and complete cleanup. The unrelated Community Connect harness hunks and
its migration/test remain separately owned.

The role-projected Service Catalog UI is complete: a new operator with sufficient authority can
create and activate the first Service Definition, and eligible Client operators can assign it
without receiving the private Definition identity. Membership invitation/acceptance, role mutation,
removal/history, first Administrator continuity, and ownership transfer remain parked pending
explicit product/security policy.

Final validation in the current protected-work superset passed after a clean Supabase reset: all
57 pgTAP files with 5,690 assertions; all 100 Vitest files with 3,093 tests; ESLint; TypeScript;
production build; the general, Artwork, Renewal, Membership, and deterministic Service Catalog
concurrency suites; and all 13 secure Chromium journeys. The 57th pgTAP file and the Community
scenarios in the general harness belong to the protected Community Connect work and are not part of
this commit. Commit-scoped evidence includes the 59-assertion Service Catalog contract, its
deterministic concurrency harness, focused application coverage, and the Service Catalog Chromium
journey. `git diff --check` also passed.

Clean committed baseline verification at `3c34b86` passed from an isolated worktree with no
Community migration/test or protected harness changes: ESLint, TypeScript, 100 Vitest files with
3,095 tests, production build, 56 pgTAP files with 5,593 assertions, general plus Artwork,
Renewal, Membership/Organization, and Service Catalog concurrency, and all 13 accepted Chromium
journeys. The repair synchronized the Playwright lockfile and let secure local bootstrap fall back
from absent generated start secrets to transient captured `supabase status`; the service-role key
was neither persisted nor passed to Playwright. The clean worktree remained clean.

The protected Community test is exactly one additional pgTAP file with 97 assertions, and its
general-concurrency scenarios exist only in the protected unstaged harness. Never blend those
superset totals into committed validation evidence.

Legacy authenticated UUID-returning Service RPCs predate Service Catalog V1. Production Atlas UI
uses the UUID-free code/version contract, but the accepted V1 wrappers, foundation tests, general
harness, runtime compatibility test, and protected Community test still depend on the legacy
functions. Their selected-Organization and role checks remain intact. Retirement requires one
coordinated forward migration with the protected Community workstream; do not remove or weaken
them independently.

Client Core is now independent from optional Service Delivery. Core Client identity, Contacts,
Locations, ownership, and safe Client 360 remain available without `client_operations`; Service
Catalog, Client Services, obligations, occurrences, onboarding, and Service attention remain
entitlement-gated. Direct Mail is unchanged and independently private.

Managed Service Control Plane V1 adds explicit platform-provisioned provider-to-client
relationships, terminal revocation, six bounded scope families, individual operator assignments,
least-privilege effective roles, opaque managed selection, and immutable control/delegated mutation
evidence. An archived client execution Membership supplies same-Organization evidence lineage but
never active authority. Existing Client Core and entitled Service Delivery resolvers explicitly opt
in; Direct Mail, Finance, Tasks, raw reads, Sales adapters, Reporting, and future Client Requests
fail closed. The shell makes managed context persistent and unmistakable, and Client Owners can
revoke access immediately without deleting history.

Final Managed Service Control Plane validation passed after a clean Supabase reset: all 61 pgTAP
files with 5,817 assertions; all 115 Vitest files with 3,253 tests; ESLint; TypeScript; production
build; the general, Artwork, Renewal, Membership/Organization, Service Catalog, and Managed Service
concurrency suites; and all 17 accepted Chromium journeys. The browser matrix passed 15 journeys in
the full run and the two navigation-selector repairs together immediately afterward. The dedicated
Managed Service journey covers assignment, opaque selection, managed Dashboard attention, Client
360, Service Catalog, cross-client and private-module denial, client-side terminal revocation,
immediate stale-session denial, immutable history, and complete fixture cleanup. `git diff --check`
also passed.

The next autonomous starting point is the provider- and operator-scoped Managed Client Portfolio
Command Center. Aggregate only active relationships and assignments, implemented scope-safe queues,
and authoritative existing evidence; do not infer automation or complete-window health.

Dependency security triage found one direct production framework finding and five transitive
findings. Atlas now uses aligned Next.js and ESLint configuration `16.3.2`; the installed tree uses
Sharp `0.35.3`, PostCSS `8.5.23`, Nano ID `3.3.18`, JS-YAML `4.3.1`, and Brace Expansion `1.1.18`
and `5.0.9`. `npm audit` reports zero vulnerabilities. No force or semver-major upgrade was used.

Maintenance validation passed ESLint, TypeScript, all 115 Vitest files with 3,253 tests,
production build, a clean Supabase reset, all 61 pgTAP files with 5,817 assertions, the general,
Artwork, Renewal, Membership/Organization, Service Catalog, and Managed Service concurrency
suites, all 17 accepted Chromium journeys, owned browser fixture cleanup, and `git diff --check`.
The first sandboxed build attempt encountered a Windows permission lock on generated
`.next/trace-build`; removing only that verified generated file outside the sandbox produced the
successful authoritative build.

Managed Client Portfolio Command Center V1 is implemented over four authenticated browser RPCs and
two private helpers. The provider projection aggregates only active, entitled, Service-scoped
assignments and relationships with underlying effective-role authority. It emits safe labels,
Organization-local dates, opaque item keys, relationship/queue evaluation counts, truncation, and
completion metadata. Human Action Required covers due or overdue open Occurrences; Upcoming covers
the next seven client-local dates; Recently Completed covers satisfied Occurrences in the prior
seven client-local dates. Waiting on Client and Waiting on External Party are visibly unsupported,
not empty inferred queues.

Item entry is bound to the opaque evidence key and atomically revalidates relationship, assignment,
scope, entitlement, timezone, role, and current work before selecting the managed Client. The focus
projection revalidates again. Satisfy and waive use an opaque wrapper over the accepted occurrence
operation with normalized required evidence, exact replay, changed-replay rejection, stale-state
denial, and safe redaction. Root-layout invalidation on managed entry and provider return prevents
stale Organization or navigation presentation after a context mutation.

The application adds a provider-only Portfolio navigation destination, filters over only the
authorized bounded snapshot, complete/incomplete/unavailable states, exact-work cards, pending
locks, focused resolution, and durable recent-completion presentation. Direct Mail, Finance, Sales,
Reporting, raw Tasks, Client Requests, UUIDs, operation identifiers, and Storage locators remain
absent. The existing managed-service Chromium journey now covers authorized and unauthorized
Portfolio projection, filter behavior, opaque exact entry, visible context switch, completion,
provider return, recently completed evidence, later managed access, terminal revocation, and zero
fixture residue.

Final Portfolio validation passed ESLint; TypeScript; all 119 Vitest files with 3,290 tests;
production build; a clean Supabase reset; all 62 pgTAP files with 5,863 assertions; the general,
Artwork, Renewal, Membership/Organization, Service Catalog, and Managed Service concurrency suites;
and every one of the 17 accepted Chromium journeys. The browser matrix passed 15 journeys in the
full run; one transient owner login and one pre-existing paid-Artwork status assertion both passed
immediately in a clean focused rerun. The new managed-service Portfolio journey passed in both its
focused run and the full matrix, all browser fixture cleanup completed, and `git diff --check`
passed.

The next autonomous starting point is Client Requests and Approvals V1. Treat it as a distinct
aggregate; do not redefine Tasks. Begin without attachments if private immutable upload reuse cannot
be proven within the milestone, and do not claim outbound communication execution from a channel
record alone.

Client Requests and Approvals V1 is complete as a private authoritative aggregate. Provider
operators with the explicit Client Requests relationship and assignment scope can create, respond,
resolve, and cancel through archived execution lineage; Client Owners and Administrators can see
safe Requests in their Organization and record constrained responses but cannot perform provider
review. Revocation immediately removes delegated reads and mutations. Actor-bound opaque Request
keys, selected-Organization checks, role projection, restricted redaction, immutable events and
operations, exact replay, changed-replay conflict, stale-version denial, and source-lineage dedup
remain PostgreSQL-owned.

Client 360 now creates and lists Requests. Client Command Center projects REQUESTED as Waiting on
Client and RECEIVED as Human Review Required. The Managed Client Portfolio adds the same queues,
client-local overdue urgency, exact atomic managed-context entry, and complete evaluation metadata;
zero Request rows is complete only through the explicit sentinel. RESOLVED and CANCELED disappear
from active attention while focused immutable history remains. Channel selection records external
communication without claiming execution. Attachments and linked Tasks are deliberately deferred;
V1 rejects Task linkage and tells users to use a separate secure channel for credentials.

Independent review found and the milestone repaired credential-like text acceptance, mutation by a
redacted provider lineage, unsupported linked-Task input, pre-hydration command exposure, incomplete
zero-row Portfolio semantics, loose command-result matching, UTF-16 browser limits, and operation-ID
reuse after successful creation. Security coverage also proves payment-card and Unicode
format-control rejection, wrong Organization, unauthorized provider and Client actors, forged
opaque keys, restricted-content redaction, revocation, and no raw identifiers or unsafe errors.

Final Client Request validation passed 124 Vitest files with 3,353 tests, ESLint, TypeScript,
production build, clean Supabase reset, all 63 pgTAP files with 5,943 assertions, every committed
concurrency harness including the six-scenario dedicated Client Request suite, the focused secure
Request and Managed Service Chromium journeys, all 18 accepted Chromium journeys in one 3.6-minute
run, and `git diff --check`.

The next autonomous starting point is Service Delivery Playbooks V1. Use immutable Playbook
versions and explicit application to existing Service Obligations and Client Requests; do not build
a generic workflow designer or silently assign a person from a default role.

Service Delivery Playbooks V1 is complete as a private Service-owned version aggregate. Owners and
Administrators can create the next draft, atomically replace constrained obligation and Request
templates, activate an immutable version, review version history, and launch an eligible Client
Service with an explicit owner and first delivery date. Application composes the accepted Client
Service, obligation, and Request commands in one transaction and stores exact version, template,
application, child, event, and operation lineage. Request templates require current delegated
Client Request authority; revocation or missing scope rolls back the entire launch.

Browser reads and commands use Service code plus actor-bound opaque Playbook, Client, owner, and
application keys. Draft replacement and lifecycle commands preserve exact replay, changed-replay
conflict, stale revision denial, safe error redaction, hydration locks, and same-tick double-submit
locks. Active versions are immutable and existing Client Services do not auto-adopt newer versions.

Playbook validation passed a clean combined Supabase reset; 74 focused pgTAP assertions; 45 focused
Vitest tests; TypeScript with incremental output disabled; scoped ESLint; `git diff --check`; and a
dedicated concurrency harness covering one-winner activation, one-winner application, exact replay,
zero loser evidence/residue, and complete cleanup. Generic Request attachments remain parked
because the accepted Artwork Storage contract is purpose-bound and no generic malware-scanned
immutable Request upload boundary exists. Task templates, per-obligation assignees, configurable
completion evidence, recurring Requests, and adoption remain intentionally absent.

Client Activity Timeline V1 is complete as a read-only bounded projection on Client 360. It derives
safe entries from immutable Client, Contact, Location, Client Service, Service occurrence and
resolution, and Client Request evidence without creating a duplicate activity table. Owners and
Administrators can view their Organization's timeline. Managed operators require current
`client_core`; Service and Request event families independently require `service_delivery` and
`client_requests`, and revocation denies the read immediately.

Entries contain only actor-bound opaque activity keys, constrained event kinds, safe summaries and
context labels, coarse actor categories, Client-local timestamps, and optional opaque Client
Request destinations. Restricted Request titles are replaced by `Restricted request`. Opportunities,
Tasks, organization-level managed relationship events, financials, Direct Mail, raw payloads, and
internal identifiers remain absent. The 30/90-day, 50-row bound reports truncation explicitly, and
unconfirmed timezone authority cannot produce a no-activity claim.

Focused Timeline validation passed 23 pgTAP assertions; 36 Vitest tests across the loader,
presentation, and Client page; TypeScript with incremental output disabled; scoped ESLint; and
`git diff --check`. Coverage includes direct and delegated projection, independent scope gating,
restricted redaction, wrong Organization, revocation, opaque-only DTOs, ordering and metadata
validation, complete zero rows, truncation, missing-timezone incompleteness, and safe failures.

Client Service Reporting V1 is complete as a bounded PostgreSQL projection plus immutable snapshot
aggregate. Delegated operators require a current relationship and assignment, Client Operations
entitlement, and Reporting plus every underlying source scope. They select a Client-local window,
review derived occurrence and standard Playbook-linked Request facts, and add normalized summary
and priorities. Restricted Requests are omitted and incomplete or truncated source evaluation
cannot be finalized.

Finalization re-locks and re-derives evidence, appends one immutable snapshot, and treats a
correction as a superseding revision. Exact replay, changed replay, stale revision, concurrent
one-winner behavior, and immutable events/operations are authoritative database contracts. Direct
Client Owners and Administrators can read finalized history only; drafts and live preview remain
provider-only. Reporting database validation passed a clean reset, 46 focused pgTAP assertions,
and the dedicated concurrency harness.

The next starting point is Simple Client Home V1. It must be selected-Organization-wide,
direct Owner/Admin-only, plain-language, complete before healthy claims, and backed only by
authoritative Request, managed-work, recent-completion, and finalized-report evidence.

Simple Client Home V1 is complete as one selected-Organization-wide PostgreSQL projection and a
direct Client Owner/Admin-only browser destination. It presents Client attention, work that 304 is
authoritatively assigned to perform, recent completion evidence, and the latest immutable finalized
Service report. Managed contexts and all other roles are denied.

Provider-work language requires current relationship and assignment evidence plus the applicable
scope and is deduplicated across operators. Restricted Request content is generic. Provider-private
names, individual operators, Tasks, financials, Direct Mail, internal statuses, raw identifiers,
and arbitrary operational notes remain absent. Client-local timezone, source count, truncation, and
completion are explicit, so no healthy statement is inferred from unavailable or partial evidence.

Client Home validation passed a full migration reset, 20 pgTAP assertions, 75 focused Vitest tests,
TypeScript, scoped ESLint, and `git diff --check`. The next starting point is Managed Lead Intake and
Follow-Up V1 behind current delegated Sales authority; no unauthenticated public intake is implied.

Managed Lead Intake and Follow-Up V1 is complete as a private managed-service Sales aggregate. It
does not reuse Direct Mail Opportunities because those require Advertiser and campaign-oriented
commercial semantics that do not truthfully describe generic managed-service demand. Current
relationship, assignment, `sales` scope, and eligible effective role are revalidated for every read
and command. Every lead has an explicit provider assignee, required first follow-up date, immutable
contact-attempt evidence, bounded urgency, exact replay, changed replay, stale-version denial, and
safe browser projection. No unauthenticated intake route exists.

Managed Lead validation passed the clean expansion reset, 53 pgTAP assertions within the combined
119-assertion checkpoint, focused application tests within the 105-test Client Home/Lead run, and a
two-scenario dedicated concurrency harness.

Sites Studio was inspected at commit `50078a4`. Its README and roadmap explicitly require it to
remain independent from Atlas Core, and it exposes no stable cross-product identity, project,
status, or event contract. Atlas therefore records no fake Sites status. A future integration needs
an approved versioned contract and coordinated change in both products. The 304 starter-package
audit likewise found no authoritative included-services, pricing, eligibility, or approval rules;
no speculative package was created.

Client Collaboration Destinations V1 is complete. Client Home now emits strict actor-bound focused
destinations for requested, provider-review, and recently resolved Client Requests and for the
latest immutable finalized Service report. Exact report focus is resolved in PostgreSQL independently
of the 50-row history bound. Client 360 exposes Service Reports only under entitlement- and scope-
aligned authority, and Client Request/report mutations invalidate Client Home. Repeated, malformed,
mixed-mode, stale, wrong-Organization, and revoked locators fail closed without raw identifiers.

Validation passed a clean reset, 31 focused pgTAP assertions, 130 focused application tests,
TypeScript, scoped ESLint, `git diff --check`, and focused real Chromium Request and Reporting
journeys with disposable cleanup. The next starting point is Managed Lead Portfolio Attention V1.
The existing Direct Mail Opportunity aggregate remains structurally incompatible with general
managed sales; conversion needs a separately decided general Opportunity boundary rather than a
forced Advertiser or postcard record.

General Sales Opportunities V1 resolves that boundary with a new selected-Organization aggregate,
leaving legacy Direct Mail Opportunities unchanged. Direct Sales roles and currently authorized
managed Sales operators receive strict opaque projections, eligible owner/Client/Service choices,
required next-action evidence, bounded commercial value, exact replay, stale versions, immutable
events, and terminal Won/Lost history. Service interests create no operational Service state.

Focused validation passed a clean reset, 63 pgTAP assertions, 108 application tests, a dedicated
two-session terminal concurrency race, a real Chromium Won/Lost lifecycle outside Direct Mail,
TypeScript, scoped ESLint, and `git diff --check`. The next implementation is one-time atomic
Qualified Lead conversion. Do not close a Lead as `closed_won` for conversion; add an explicit
terminal Converted state and preserve all contact-attempt evidence.

Managed Lead Conversion V1 adds an explicit Qualified-only command that atomically creates one New
General Sales Opportunity and transitions the Lead to terminal Converted. It preserves immutable
attempt history, stores private same-Organization source lineage, revalidates current managed Sales
authority plus owner and Service eligibility, and clears duplicate qualified-Lead attention. Manual
closed-won/lost Lead behavior remains distinct.

Validation passed a clean reset, 52 pgTAP assertions, 90 application tests, all five dedicated
conversion concurrency scenarios, and the full managed-service Chromium journey including
conversion, Opportunity visibility, attention clearing, revocation, and zero residue. No Direct Mail
or operational Service record is created by conversion.
