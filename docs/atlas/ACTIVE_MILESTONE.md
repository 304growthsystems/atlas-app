# Active Milestone: Managed Client Provisioning V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Give one explicitly authorized platform/provider operator a safe browser workflow to create or
select a managed Client Organization and atomically establish the minimum authority needed for a
controlled pilot. Ordinary Organization roles never imply platform provisioning authority.

## Capability

PostgreSQL resolves an individual, platform-granted provisioner capability tied to an active
provider and direct provider Owner/Administrator context. One command creates or stale-safely
selects an eligible Organization, confirms an IANA timezone, records only general customer modules,
creates a bounded managed relationship, assigns one eligible provider operator with no broader
scope, and records normalized initial Owner invitation preparation.

The command is atomic, exact-replay and changed-replay safe, and serializes concurrent operation
replay to one Organization, relationship, assignment, provisioning record, and operation. Direct
Mail is not a module or inherited scope and remains disabled. The UI renders only safe names and
indexes; actor-bound opaque keys remain server-bound and raw identifiers never enter the DOM.

## Acceptance

Focused application coverage proves strict projection and response parsing, create/existing paths,
server-bound candidate selection, manual-delivery truthfulness, pending locking, exact replay, safe
error mapping, and unsafe presentation coarsening. pgTAP proves least privilege, ordinary Owner
denial, explicit-capability success, IANA confirmation, module/scope constraints, Direct Mail
absence, exact and changed replay, stale selection, immutable evidence, terminal capability
revocation, and zero failed-command residue. A two-session harness proves one concurrent winner and
one replay with bounded exact-ID cleanup and zero residue.

## Validation

Validation passed ESLint, standalone TypeScript, all 174 Vitest files with 3,852 tests, production
build, zero-vulnerability audit, a clean local Supabase reset, all 81 pgTAP files with 6,721
assertions, all 14 committed concurrency commands, and complete Chromium 23/23 in 6.7 minutes.
Focused provisioning coverage includes 34 Vitest tests and 53 pgTAP assertions. The final
fixture-scoped Auth, Organization, and Artwork Storage residue query was `0|0|0`; `git diff --check`
also passed.

## Remaining Risks

Initial Owner preparation is evidence only until the next milestone issues a one-time opaque
invitation. Platform capability grants remain private administrative configuration; no broad
self-service platform administration is introduced. Hosted-preview and production configuration,
trusted-source provisioning, source key rotation, email delivery, deployment, scheduling, and
monitoring remain incomplete and are not implied by local provisioning success.

## Next

Implement Initial Client Owner Invitation and Acceptance V1 using the prepared normalized identity,
one-time opaque secret, server-side hash, immutable issuance/acceptance evidence, email identity
match, exact replay, concurrency safety, manual delivery truthfulness, and direct Client entry.
