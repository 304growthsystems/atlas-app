# Active Milestone: Client Activity Timeline V1

Status: completed by the product commit containing this document.

## Objective

Give authorized provider operators and Client Owners or Administrators one trustworthy,
human-readable Client 360 history derived from existing immutable evidence.

## Decision

The timeline is a bounded PostgreSQL projection, not a generic activity table. V1 derives Client,
Contact, Location, Client Service, Service occurrence/materialization/resolution, and Client Request
events. It deliberately omits raw audit payloads, Opportunities, Tasks, managed-relationship events,
financials, Direct Mail, and unsupported Playbook application events where safe Client attribution
or role projection is not yet exact.

Direct access is limited to the Client Organization Owner and Administrator. Delegated access
requires the active selected managed assignment and `client_core`; Service activity additionally
requires `service_delivery`, and Request activity requires `client_requests`. Revocation is checked
at execution time. Restricted Request titles are replaced by a generic label. Actor identity is
coarsened to Client team, provider team, or Atlas.

The browser receives only actor-bound activity keys, safe summaries/context, constrained kinds,
optional actor-bound Request destinations, Client-local timestamps, and completeness metadata.
The 30- or 90-day view is limited to 50 rows. Truncation and an unconfirmed/invalid Organization
timezone explicitly produce incomplete semantics; a no-activity statement appears only for a
complete evaluated window.

## Acceptance

The focused contract passes 23 pgTAP assertions, 36 Vitest tests, TypeScript, scoped ESLint, and
`git diff --check`. Coverage proves direct and delegated role projection, independent source-scope
gating, restricted Request redaction, wrong Organization and revoked-assignment denial, opaque-only
DTOs, Client-local 30/90-day windows, truncation, complete zero rows, incomplete timezone semantics,
strict payload parsing, safe error containment, and Client 360 integration.

## Next

Build Client Service Reporting V1 from authoritative bounded evidence. Add Playbook application
events to the timeline only through the committed exact Client Service application lineage.
