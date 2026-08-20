# Active Milestone: Membership Read Boundary V1

Status: completed by the milestone commit containing this document.

## Objective

Close the controlled-pilot identity exposure that allowed an authenticated internal user to read
raw Membership rows for every Organization they belonged to, regardless of selected-Organization
context or documented member-view role.

## Authoritative contract

Application roles have no direct `organization_memberships` table privilege or RLS policy. A
caller resolves only their active selected internal Membership through a no-argument PostgreSQL
projection. Onboarding and Organization selection consume a separate self-only choice projection;
its browser values are deterministic per-user opaque keys, not Organization UUIDs.

The opaque selection command safely restores a missing Profile for an existing internal member,
denies archived Profiles, and serializes the caller Profile, target Organization, and Membership
before revalidating authority and changing selection.
The former raw-UUID selection command is no longer executable by authenticated callers.

Artwork presentation no longer reads Membership rows. Its existing display-name projection is
restricted by documented role scope: Owner/Administrator may resolve same-Organization members,
Sales Manager only the sales team, and Salesperson/Designer only identities in their authorized
Artwork lineage. It returns no user ID, email, or role, and malformed or identifier-shaped
presentation values fail closed or render as neutral labels.

## Operator experience

Auth-only users still reach first-run onboarding. Existing internal Memberships reach Organization
selection, external-only Memberships receive the established safe workspace denial, and valid
multi-Organization operators switch through named opaque choices. Current workspace consumers keep
the established server context shape, so downstream selected-Organization behavior is unchanged.

## Acceptance

Focused pgTAP proves zero direct Membership policies/grants, exact RPC ACLs, internal/external,
multi-Membership, inactive and missing Profile behavior, inactive Membership/Organization,
forged/foreign/raw choice rejection, selected context, and the full role/lineage attribution
matrix. A dedicated two-session harness proves selection fails closed when Membership or
Organization archival wins the race. Application tests prove strict DTO parsing, all routing
branches, safe disambiguated labels, opaque DOM values, safe error redaction, and no Membership
table fallback. Real Chromium acceptance switches a local Owner between two Organizations and
verifies neither Organization nor Membership UUID appears in selector markup.

## Parked

Invitations, first Administrator creation, member removal, role changes, ownership transfer, and a
generic pilot-readiness checklist remain separate product/security decisions. The audited missing
Service Catalog UI is the next implementation-ready controlled-pilot blocker.
