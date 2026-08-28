# Controlled Pilot Blocker Audit

Date: 2026-08-27

## Exact path to a managed Client

Before this sprint, Atlas already had the operational path after a managed relationship existed:

1. A platform-created provider-to-Client relationship and individual operator assignment grants
   bounded delegated scopes through the Managed Service Control Plane.
2. The operator selects the managed Client through an actor-bound opaque key.
3. Managed Portfolio and Managed Sales First-Use derive Lead, Opportunity, Won Client, onboarding,
   Service, Client Request, and reporting progress from authoritative evidence.
4. Trusted Website Lead Intake verifies exact request bytes with an Ed25519 public key and derives
   Organization, Client, relationship, and routing authority only from private source configuration.
5. Client Home, Client Requests, and finalized Service Reports already project direct Client roles
   without provider-only, restricted, financial, or identifier leakage.
6. Relationship or assignment revocation immediately denies new delegated access while immutable
   execution evidence remains.

## What was already complete

- Selected-Organization tenancy and direct Membership authority.
- General Client Core and optional Client Operations entitlement boundaries.
- Private Direct Mail entitlement isolated from ordinary module and managed-service authority.
- Managed relationship, scope, operator assignment, selected context, revocation, replay, stale,
  and concurrency contracts.
- General Sales Lead and Opportunity workflows through Won Client linkage.
- Guided sold-Service decision, Playbook activation, Client Requests, recurring work, and reporting.
- Trusted signed website ingestion and its replay/concurrency boundary.
- Deterministic local Chromium fixtures with bounded Auth/database/Storage cleanup.

## Blocking gaps at sprint start

- No authenticated platform capability could compose a managed Client Organization, timezone,
  general modules, relationship, and first operator assignment in one transaction.
- No one-time invitation allowed the initial Client Owner to obtain their own Membership safely.
- Trusted source rows still required direct platform SQL and had no provisioner/readiness contract.
- No one evidence-derived view distinguished local pilot readiness from hosted-preview and
  production configuration.
- No single browser journey began with platform provisioning and continued through direct Client
  invitation acceptance, signed intake, delivery, reporting, and revocation.

## Priority 1 resolution

Managed Client Provisioning V1 closes the first gap. A private platform-granted capability tied to
one active provider Owner/Administrator is now distinct from every Organization role. One atomic
RPC creates or stale-safely selects an eligible Organization, confirms a PostgreSQL-validated IANA
timezone, records selected general modules, establishes a bounded relationship, assigns one named
operator through archived execution Membership lineage, and prepares a normalized initial Owner
email for the invitation milestone. Exact operation replay returns the established result; changed
replay, stale selection, role/scope escalation, and partial writes fail safely.

Direct Mail is absent from the module contract and remains disabled. No Campaign, Placement,
Artwork, production, Client, Lead, Opportunity, Service, Task, or Request record is created. The
browser receives only safe names, enums, booleans, and actor-bound opaque keys. No email is claimed.

## Priority 2 resolution

Initial Client Access Invitations V1 closes the second gap. The prepared Owner, or one optional
initial Administrator, receives fixed authority through a one-time opaque secret whose plaintext is
never stored and whose manual-delivery link is returned only once. Authenticated acceptance matches
normalized email, revalidates current Organization and invitation state, creates one active
Profile/Membership transactionally, and enters Client Home. Revocation, expiration, wrong identity,
existing Membership conflict, exact replay, concurrent acceptance, and zero residue are proven.
Atlas truthfully performs no automated email delivery.

## Remaining sequence

1. Platform trusted website source provisioning and factual source readiness.
2. Evidence-derived local/preview/production readiness.
3. Complete controlled-pilot browser and concurrency acceptance with zero residue.
4. In-application action notifications only after the full pilot journey is green.
