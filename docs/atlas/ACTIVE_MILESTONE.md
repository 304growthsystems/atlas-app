# Active Milestone: Client Collaboration Destinations V1

Status: completed by the product commit containing this document.

## Objective

Make direct Client Home and Client 360 evidence actionable through current-actor opaque Request and
finalized-report destinations without weakening the accepted Request or Reporting aggregates.

## Decision

The Client Home projection emits a destination only when an accepted focused workflow exists.
Requested, received, and recently resolved Requests use the existing actor-bound Request key and
focus resolver. The latest immutable finalized report uses an actor-bound snapshot key resolved by
one exact PostgreSQL RPC; focused reads never scan or expose broader report history. Report history
remains a separate bounded role-projected view.

Report discovery follows Client Operations entitlement and current delegated Reporting plus source
scope authority. Client 360 exposes Service Reports only when that same coarse authority is present.
Malformed, repeated, mixed-mode, stale, foreign-Organization, or revoked destinations fail closed.
The accepted Request lifecycle has no correction-return transition, so Atlas does not simulate a
correction action with labels or notes.

## Acceptance

The migration passed a clean Supabase reset and 31 focused pgTAP assertions. Focused application
coverage passed 130 tests before browser integration. The Client Request Chromium journey enters
through mobile Client Home, records the exact response, observes provider-review and resolved state,
and preserves restricted redaction. The managed-service journey covers Client 360 report discovery,
provider finalization, exact Client snapshot focus, bounded history, print presentation, wrong-
Organization denial, revocation, and zero fixture residue.

## Next

Project authoritative managed-lead attention into the provider Portfolio with Sales-scope authority,
minimal contact context, Client-local urgency, exact focused entry, and complete-window semantics.
