# Active Milestone: Simple Client Home V1

Status: completed by the product commit containing this document.

## Objective

Give Client Organization Owners and Administrators one plain-language home for attention,
304-managed work, recent completion evidence, and the latest finalized Service report.

## Decision

Client Home is selected-Organization-wide because one Client Organization may contain several
Client records. It is direct-context only: any managed-assignment marker and every role other than
Owner or Administrator is denied. One bounded PostgreSQL projection derives Client attention,
scoped provider work, recent completions, and the latest immutable finalized report.

“304 is working on” requires current relationship and assignment evidence plus the applicable
managed scope and is deduplicated across operators. Restricted Request content is generic. Provider
names, individual operators, Tasks, financials, Direct Mail, internal statuses, identifiers, and
arbitrary operational notes remain absent. Client-local timezone and source completeness are
explicit; an empty or healthy statement appears only after complete untruncated evaluation.

## Acceptance

The milestone passed a full local migration reset, 20 focused pgTAP assertions, 75 focused Vitest
tests, TypeScript, scoped ESLint, and `git diff --check`. Coverage proves direct role isolation,
managed-context denial, wrong-Organization denial, relationship/scope gating, assignment
deduplication, restricted Request redaction, finalized-only report selection, timezone failure,
truncation, complete zero semantics, strict DTO parsing, safe presentation, and navigation gating.

## Next

Build Managed Lead Intake and Follow-Up V1 behind the existing managed `sales` scope with explicit
assignment, durable contact-attempt evidence, bounded attention, replay safety, and no public intake.
