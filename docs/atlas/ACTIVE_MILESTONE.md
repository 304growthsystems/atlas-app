# Active Milestone: Production Handoff V1

Status: completed by the milestone commit containing this document.

## Objective

Complete the operator journey from validated Artwork through production release,
immutable production package creation, secure handoff downloads, and recorded printer
submission without introducing a parallel production model. The accepted baseline is
`87cb925 feat: add command center resolution paths`.

## Delivered contract

- The existing PostgreSQL production-readiness, release, package, and printer-submission
  workflows remain authoritative. Campaign, readiness, and package projections must agree
  before the application exposes any production command.
- Package operation replay now compares the complete ordered preflight payload in addition
  to the manifest and fingerprints. Same-state replay re-downloads and rehashes current
  source evidence; changed evidence conflicts without duplicate package or audit rows, while
  replay after later lifecycle progression remains historical.
- The authenticated package projection is hash-free and includes structured manufacturing
  specifications, current integrity state, and safe immutable printer-submission readback.
  Full manifest hashes remain available only through a service-role resolver used by the
  download route, which verifies the digest before returning a hash-free manifest file.
- First printer submission revalidates the exact package child, current print-ready Artwork,
  and current Storage object identity, version, MIME, and byte evidence. Stale evidence
  leaves the Campaign, submission table, and audit log unchanged.
- The Campaign page presents production stage, deadlines, Placement Artwork state,
  manufacturing specifications, integrity blockers, downloads, and printer evidence.
  Salespeople retain their permitted Campaign page without invoking restricted production
  reads.
- Command Center package and printer actions deep-link to the exact Campaign sections. The
  stale-package state is instead a non-actionable production-review blocker. The
  full browser acceptance journey completes release, package creation, and printer handoff
  through real application routes and authoritative commands.

## Acceptance

PostgreSQL coverage proves exact and changed replay, selected-Organization and role denial,
hash-free projection, service-only manifest resolution, safe submission readback, stale
Storage rollback, immutable evidence, and existing submission replay. Application coverage
proves strict DTO validation, redaction, state reconciliation, integrity blocking, safe
errors, restricted-role behavior, and exact Command Center anchors. Existing production
concurrency harnesses remain the authority for same-operation replay, changed-operation
conflict, release/package races, and one-submission outcomes.

## Out of scope

No printer API integration, ZIP export, delivery/mail evidence, production closeout,
renewals, CRM redesign, onboarding redesign, reporting expansion, or Sites Studio integration
was introduced.
