# Active Milestone: Managed Lead Detail and Attempt Timeline V1

Status: completed by the product commit containing this document.

## Objective

Give authorized 304 operators and direct Client Owners/Administrators one exact lead workspace that
shows authoritative lead state and immutable contact-attempt history without creating a duplicate
event log or exposing provider-private evidence.

## Decision

One actor-bound opaque lead key resolves an exact selected-Organization read in PostgreSQL. Managed
provider readers require the current relationship, individual assignment, Sales scope, eligible
effective role, and assigned-lead authority. Direct Client Owners and Administrators may read their
own Organization's safe projection; other Client roles are denied. Portfolio entry atomically
selects the exact managed Client and preserves the validated key in the detail destination.

The timeline is newest-first immutable contact-attempt evidence, bounded to at most 100 rows. Client
output removes provider context, attempt summaries, and individual operator attribution. Provider
output retains safe working evidence. Timestamps use the Client Organization timezone; an invalid or
unconfirmed timezone and truncation both prevent complete-history semantics.

No source-submission identity exists in the accepted manual lead aggregate. Atlas therefore does not
deduplicate by name, email, phone, or free text. Existing command operation replay remains exact and
conflicting payload replay remains rejected; a trusted-source dedup contract is parked with the
Sites Studio integration boundary.

## Acceptance

A clean Supabase reset applies the detail migration. Focused coverage passes 26 pgTAP assertions and
33 application tests across exact route loading, strict DTO parsing, provider and Client projection,
workspace navigation, stale/error coarsening, and pending/double-submit behavior.

## Next

Do not force conversion into Direct Mail Opportunities. Resolve the general Sales Opportunity and
lead-to-Service reporting lineage decisions before implementing conversion or report snapshots.
