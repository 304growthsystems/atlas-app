# Active Milestone: Trusted Website Source Provisioning V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Allow an explicitly authorized platform operator to configure the accepted signed Website Lead
intake contract without direct SQL, ordinary Organization authority, a Sites Studio code change, or
storage of any private signing key.

## Capability

The existing individual managed-Client provisioner capability now gates source configuration and
readiness. PostgreSQL projects actor-bound opaque target candidates only for active provisioned
managed Clients with an eligible Sales routing assignment. One atomic command creates or
reconfigures a source, validates canonical raw 32-byte Ed25519 public-key Base64, fixes the schema,
derives Organization and optional Client from source configuration, bounds replay/body/follow-up
policy, and records immutable operation and version events. Existing sources may rotate keys,
change routing within the same managed relationship, or change active state, but cannot move to
another Organization.

The generated public source identifier is returned once on creation and absent from exact replay
and later projections. Readiness shows safe names, an abbreviated SHA-256 public-key fingerprint,
active state, current routing eligibility, last accepted submission, last verified-source safe
failure category, bounded policy, and the factual external/human-gated Sites Studio production
step. It exposes no UUID, full source identifier, verification key, signature, request body, or
private key.

## Acceptance

Focused application coverage proves strict exact-shape parsing, explicit-capability hiding,
canonical key validation, normalized bounded inputs, one-time source identifier handling,
reconfiguration/version binding, pending locks, readiness presentation, and safe error redaction.
Fifty-eight pgTAP assertions prove private tables and helpers, ordinary Owner denial, actor-bound
targets, public-key-only storage, immutable operation/events, exact and changed replay, replay after
later routing revocation, key rotation, inactive fail-closed verification, immutable Organization
targeting, safe failure health, stale-owner denial, and no partial source. A real two-session harness
proves one creator and one exact replay with one source/event/operation and zero fixture residue.

The accepted signed-intake endpoint remains source-derived: payloads cannot choose Organization,
Client, relationship, or routing assignment. Verified-source failures are recorded only as one of
five coarse categories after signature verification; unknown identifiers and invalid signatures
cannot manufacture readiness status, and health persistence never changes the redacted HTTP result.

## Validation

Validation passed ESLint, standalone TypeScript, all 181 Vitest files with 3,886 tests, production
build, zero-vulnerability audit, a clean local Supabase reset, all 83 pgTAP files with 6,849
assertions, the new source-provisioning and existing signed-intake concurrency harnesses, and full
Chromium 23/23 in 5.9 minutes. Post-build-repair focused coverage passed 49 tests. The final
fixture-scoped Auth, Organization, and all Artwork Storage residue query was `0|0|0`; `git diff
--check` also passed.

## Remaining Risks

Sites Studio production environment configuration, hosted-preview validation, domain/hosting,
secret placement, monitoring, and operational delivery are still external and human-gated. Atlas
does not store or generate the private signing key, does not configure Sites Studio, and does not
claim hosted-preview or production readiness. V1 retains the existing platform capability as
private administrative setup and has no generic trusted-source administration for ordinary Client
or provider roles.

## Next

Implement Controlled Pilot Readiness V1 as one authoritative evidence-derived view that clearly
separates local pilot readiness, hosted-preview readiness, and incomplete production configuration.
