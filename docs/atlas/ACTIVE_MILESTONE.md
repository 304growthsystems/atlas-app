# Active Milestone: Authoritative Attention Contract Hardening

Status: completed by the milestone commit containing this document.

## Objective

Keep the Operator Command Center trustworthy as Atlas scales by correlating duplicate
domain/Task representations, deriving urgency from authoritative organization-local
dates, classifying Task content in PostgreSQL, providing focused safe destinations,
and making empty-state claims only across complete authoritative queues.

The accepted baseline is `b334d31 feat: add operator command center`.

## Delivered contract

- Workflow, Service, and Task attention remain derived from their existing domains.
- Opaque correlation groups only proven workflow-to-Task and Service-to-Task lineage.
- Immediate work is separated from a fixed seven-organization-local-day production
  lookahead; no decorative score is introduced.
- One role-safe timezone blocker replaces duplicate workflow/Service configuration
  signals and blocks unsupported local-date evaluation.
- Human-authored Tasks are classified fail-closed as restricted. PostgreSQL projects
  fixed titles and null descriptions outside supervisor or creator/assignee lineage.
- Artwork links open the exact selected-Organization placement in a highlighted focused
  workspace. Read navigation is no longer coupled to mutation authority for safe
  Campaign, Artwork, and Service destinations.
- "No current attention required" appears only when Workflow, Service, and Task reads
  all succeed, return no rows, and no queue is truncated. Positive summary evidence
  remains explicitly distinct.

## Acceptance

PostgreSQL coverage proves selected-Organization denial, foreign-tenant denial,
immutable sensitivity, cross-role redaction, stable correlation, timezone blocking,
and the inclusive seven-day/exclusive eight-day boundary. Application coverage proves
strict DTO validation, deduplicated counts, active handoff grouping, upcoming versus
immediate presentation, focused Artwork resolution, safe failures, and the complete
empty-state rule. Existing browser workflow transitions continue to prove attention
appears and disappears with authoritative Payment and Artwork commands.

## Out of scope

No notification engine, event bus, workflow-state duplicate, printer/package expansion,
CRM redesign, billing architecture, Sites Studio integration, or speculative automation
was introduced.
