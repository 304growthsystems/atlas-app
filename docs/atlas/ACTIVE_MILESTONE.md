# Active Milestone: Private Direct Mail Entitlement

Status: completed by the milestone commit containing this document.

## Objective

Keep Client Operations a general customer-eligible module while making Direct Mail a separate,
private, platform-provisioned Organization capability enforced by PostgreSQL and mirrored by the
application.

## Authority

`organization_direct_mail_entitlements` is private from all application roles. Internal users
receive only an exact boolean for their active selected Organization. Explicit false authority
always wins. Existing campaign evidence preserves legacy Direct Mail tenants only when no explicit
row exists; a new campaign-free Organization remains disabled and cannot create its first Direct
Mail resource through an authenticated RPC.

Authenticated Direct Mail entry points retain their accepted owners, signatures, search paths,
replay ordering, stale behavior, and safe errors, with a selected-entitlement guard added at the
database boundary. Existing Artwork storage predicates, Campaign raw reads, and Direct Mail Task
relations align with the same authority. Client identity and Service delivery contracts remain
independent.

## Application

Navigation, Dashboard workflow loaders/actions/summaries, all Direct Mail route layouts, and each
Direct Mail page's first awaited operation use the selected-Organization projection. Disabled
routes render a coarse not-found result before child data loaders execute. Client, Service, and
generic Task surfaces remain available, and disabled Direct Mail never creates a false complete-
window healthy claim. The disposable local Owner is explicitly provisioned only by the loopback-
guarded acceptance bootstrap.

## Acceptance

Focused database acceptance proves private authority, explicit disable precedence, selected-
Organization switching, forged RPC denial, Client compatibility, Direct Mail Task filtering, and
valid entitled mutation. Chromium acceptance proves Direct Mail discovery disappears and routes
fail closed after switching to an unprovisioned Organization, then return after switching back.

Final validation passed a clean database reset, all 60 pgTAP files with 5,694 assertions, all 109
Vitest files with 3,161 tests, ESLint, TypeScript, production build, all five established
concurrency gates, all 15 Chromium journeys, and `git diff --check`. The three concurrency
harnesses that disable triggers now explicitly remove and verify Client and private-entitlement
fixtures; the post-harness authoritative residue count is zero across Organizations, Clients,
Client Operations entitlements, and Direct Mail entitlements.

## Next

Build guided Client onboarding and Service activation from accepted Client 360 and First-Use
Readiness facts without introducing a persisted checklist or weakening controlled mutations.
