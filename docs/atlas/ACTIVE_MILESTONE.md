# Active Milestone: Won Opportunity Client Linkage V1

Status: completed by the product commit containing this document.

## Objective

Require one explicit, authoritative Client relationship before a General Sales Opportunity can
become Won, without automatic Client creation, fuzzy matching, silent merging, or Service state.

## Decision

PostgreSQL owns one atomic existing-Client or new-Client resolution and the terminal Won transition.
The command revalidates selected Organization, actor-bound Opportunity and Client references,
revision, Decision stage, current owner, active Service interests, managed Sales authority, and
Client Core authority for delegated Client creation. It appends immutable Client, Opportunity,
operation, and exact Lead-to-Opportunity-to-Client linkage evidence in the same transaction.

Possible duplicates are bounded deterministic normalized-name or exact supported contact matches.
They are warnings only. Creating a separate Client after a warning requires an explicit checkbox;
the warning set is re-evaluated at mutation time. The generic stage command cannot bypass this
decision. Exact replay returns the established Won result, changed replay conflicts, and concurrent
Won/Lost or duplicate new-Client requests leave one result with zero loser residue.

## Acceptance

A clean reset applies the forward migration. Focused pgTAP passes 41 tenant, role, scope, duplicate,
lineage, replay, stale, terminal, mutation-guard, and zero-residue assertions; the full database
suite passes 74 files and 6,457 assertions. Focused application coverage passes 40 parser, action,
page, history, and explicit-choice UI tests; the full suite passes 159 files and 3,660 tests. The
core and all eight dedicated concurrency gates pass, including Won/Lost serialization and one
Client/linkage for concurrent exact new-Client requests. All 19 secure Chromium journeys,
TypeScript, full ESLint, production build, npm audit with zero findings, and diff checks pass.

## Next

Build Guided Won-Sale Service Onboarding Handoff V1. Sold Services must be confirmed explicitly;
Service interests remain suggestions, and no Client Service, Playbook, obligation, Request, Task,
billing, or Direct Mail state may be created without the existing guided activation confirmation.
