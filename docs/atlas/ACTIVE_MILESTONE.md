# Active Milestone: Managed Service Control Plane V1

Status: completed by the milestone commit containing this document.

## Objective

Let an authorized 304 Growth Systems operator manage explicitly assigned client Organizations
from one individual login without credential sharing or routine platform-superuser authority.

## Authority

PostgreSQL owns provider-to-client relationships, terminal revocation, relationship scopes,
individual operator assignments, effective role, selected managed context, exact replay, stale
versions, and immutable control/delegated-mutation evidence. Effective authority is the
intersection of active provider Organization and Membership, active relationship, relationship
scope, active operator assignment, assignment scope, selected client Organization, client module
authority, and the target domain resolver.

Managed assignments use an archived client execution Membership only for same-Organization
foreign-key and audit lineage. It is never active authority, never appears in the ordinary chooser,
and cannot unlock legacy RPCs or raw RLS reads. Client Core and entitled Service Delivery are the
only existing domains opted into delegation in V1. Direct Mail, Tasks, financial data, reporting,
Sales adapters, and future Client Requests remain denied until separate bounded contracts exist.

## Application

Owner and Administrator users in a directly selected provider Organization can review explicit
relationships and assign or revoke individual operators within granted scopes. Client Owner and
Administrator users can view and terminally revoke their relationship. Managed client entry uses
a caller-bound opaque locator, retains provider lineage in selected context, and renders a
persistent managed-workspace banner with a safe return path. Managed navigation and Dashboard
loaders expose only currently implemented scoped domains and never claim complete portfolio health.

## Acceptance

Focused PostgreSQL and application coverage proves provisioning privilege, scope subset and role
intersection, exact and changed replay, stale versions, wrong-selection and unrelated-tenant denial,
inactive actor denial, immediate revocation, terminal historical lineage, fresh separately
authorized replacement lineage, safe projections, identifier redaction, Direct Mail/financial/Task
denial, immutable delegated evidence, pending locks, and direct-context compatibility.

## Next

Build the provider- and operator-scoped Managed Client Portfolio Command Center over only active
relationships, active assignments, implemented scopes, and authoritative existing attention.
