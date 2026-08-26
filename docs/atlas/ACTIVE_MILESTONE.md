# Active Milestone: Trusted Website Lead Intake V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Accept one bounded, authenticated website Lead from a registered external source without trusting
the request for Organization, Client, provider, assignment, or routing authority and without
creating downstream Sales, Service Delivery, Client Request, Direct Mail, or production state.

## Contract

Each platform-provisioned source maps to exactly one target Organization and an optional exact
Client, provider Organization, managed-service relationship, and Sales assignment. The source
stores only a raw Ed25519 public key. A Node-only HTTP adapter verifies the signature over the exact
request bytes plus version, source key, and signed timestamp before invoking a service-role-only
transactional RPC. Source activation, current key checksum, tenant status, relationship scope,
membership, Profile, assignment, replay window, and body limit are revalidated authoritatively.

Payloads are strict, normalized, bounded, and screened for unsafe control, secret, payment-card,
contact-permission, Service-code, and metadata input. Exact source/submission replay returns the
same receipt and Lead; changed replay conflicts; concurrent exact delivery creates one Lead, intake,
and event. Intake evidence is immutable and snapshots exact source and routing lineage. No ordinary
user can read or mutate source keys or invoke the intake functions.

## Acceptance

Focused HTTP tests passed 21/21, focused pgTAP passed 45/45, the dedicated concurrency harness
proved one accepted result plus one replay with `1|1|1` durable counts, and focused Chromium passed
1/1. The complete Chromium matrix passed 23/23 in 7.6 minutes. Independent post-run verification
returned `0|0|0|0|0|0` for the namespaced Auth, Organization, source, intake, Lead, and entitlement
fixture families.

## Validation

Full validation passed 169 Vitest files with 3,812 tests, ESLint, standalone TypeScript, production
build, `npm audit` with zero vulnerabilities, clean local Supabase reset, all 79 pgTAP files with
6,646 assertions, all 13 concurrency commands, complete Chromium 23/23, and `git diff --check`.

## Remaining Risks

The service-role credential remains a high-value server-only runtime secret. Source websites still
own bot defense, consent presentation, durable outbox behavior, throttling, and operational retry
visibility. Atlas intentionally performs no fuzzy deduplication and creates no Opportunity, Client,
Client Service, obligation, Request, Task, billing, Direct Mail, Artwork, or production state.

## Next

Define Sites Studio Sending and Outbox Contract V1 with versioned test vectors for exact-byte
Ed25519 signing, durable retry and conflict behavior, privacy-safe diagnostics, and operator-visible
delivery failure. Do not modify Sites Studio or provision production credentials in Atlas.
