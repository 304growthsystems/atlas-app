# Active Milestone: Sites Studio Sending and Outbox Contract V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Define the exact sender, signing, retry, privacy, and operator-visibility contract that a later Sites
Studio sprint can implement against the accepted Atlas website Lead intake boundary without coupling
repositories, databases, deployments, credentials, or tenant authority.

## Contract

The V1 contract fixes the endpoint, method, exact content type, Ed25519 headers and raw-byte framing,
timestamp and occurrence windows, strict payload bounds, source provisioning assumptions, response
taxonomy, and safe logging rules. It defines an at-least-once durable outbox whose source-scoped
submission identity and body remain stable while each retry receives a fresh timestamp and detached
signature. Only accepted and exact-replay responses deliver; conflicts and permanent defects require
visible operator action; ambiguous and retriable failures preserve the same identity.

Machine-readable public-key-only vectors cover accepted delivery, exact replay, a validly signed
changed replay, and one-byte tampering. No private key, private seed, credential, endpoint base URL,
or production source is committed. Sites Studio remains a separate unmodified product.

## Acceptance

All four machine-readable vectors passed independent Node Ed25519, body-hash, signed-message-hash,
JSON, and tamper verification. The committed Atlas HTTP boundary remained green under its focused
21/21 Vitest suite.

## Validation

The exact parent milestone passed 169 Vitest files with 3,812 tests, ESLint, standalone TypeScript,
production build, `npm audit` with zero vulnerabilities, clean local Supabase reset, all 79 pgTAP
files with 6,646 assertions, all 13 concurrency commands, and complete Chromium 23/23. This
documentation-only milestone additionally passed vector verification, focused HTTP 21/21, JSON
parsing, secret review, and `git diff --check`.

## Remaining Risks

Sites Studio has not yet implemented the contract. Its later sprint must prove transactional form
and outbox persistence, secret-backed signing, worker leasing, retry recovery, receipt persistence,
privacy-safe operational views, and terminal-failure remediation. Production source provisioning,
key exchange/rotation, abuse controls, and deployment monitoring remain operational work.

## Next

Implement Managed Sales First-Use V1 from authoritative Sales and trusted-intake readiness evidence.
Guide an authorized operator through real setup and first-use milestones with safe blockers and
focused destinations; do not create fictional business records, quotas, pricing, or methodology.
