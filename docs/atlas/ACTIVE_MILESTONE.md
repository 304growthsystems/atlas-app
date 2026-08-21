# Active Milestone: Client Operations Entitlement Boundary V1

Status: completed by the milestone commit containing this document.

## Objective

Make Client Operations an explicitly entitled Organization capability without turning browser
navigation into authority or regressing currently enabled tenants.

## Authority contract

PostgreSQL owns one private boolean Client Operations entitlement per Organization. Existing and
new Organizations are enabled so this boundary changes no accepted tenant behavior. An absent or
false row denies Client identity, Contact, Location, Client Service, Service Obligation, and
Occurrence reads and mutations through the shared authoritative resolvers. The entitlement row is
not selectable or mutable by anonymous, authenticated, or service application roles.

Authenticated internal users receive only one selected-Organization boolean projection. The
application rejects malformed projections, filters the Clients destination, coarsens direct Client
routes to not found, removes catalog-to-Client links, and omits Service attention and Client Service
readiness surfaces when disabled. PostgreSQL rechecks entitlement authority for every public Client
RPC, so stale rendered pages and server actions do not preserve revoked access.

## Healthy semantics

A disabled Client Operations module is not interpreted as zero Service work. Atlas skips the
Service attention and first-use readiness loaders and withholds complete-window healthy language;
independent workflow and Task surfaces remain available.

## Acceptance

Focused application coverage proves exact boolean parsing, safe failure redaction, role plus
entitlement navigation, direct-route denial, shell propagation, Service destination removal, and
Dashboard omission without false health. pgTAP proves private privileges, backfill and new-tenant
defaults, selected-Organization isolation, absent/disabled denial through public Client RPCs, and
unchanged Client, resource, Service, Obligation, Occurrence, Service attention, and first-use
readiness contracts.

## Next

Build Client 360 as a role-projected operational summary on the existing Client detail workspace.
It must derive truthful relationship and delivery readiness from authoritative Client resources,
Client Services, Obligations, and Occurrences without browser UUIDs, duplicate workflow state, or
unsupported healthy claims.
