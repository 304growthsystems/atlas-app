# Active Milestone: Guided Client Service Onboarding

Status: completed by the milestone commit containing this document.

## Objective

Give authorized Client operators one guided path from an established Client relationship to real
Service delivery work by composing accepted Client, Service Catalog, Client Service, Obligation,
Occurrence, Command Center, and Client 360 capabilities.

## Authority

The guide persists no checklist, stage, completion flag, or alternate workflow state. Its five
stages are derived on every request from selected-Organization PostgreSQL read models: primary
Contact and Location, a current Client Service, an Active Client Service, an Active Obligation,
and a materialized open Occurrence. Existing transactional commands remain authoritative for every
mutation, including role checks, selected-Organization resolution, replay, stale-state behavior,
and safe error projection.

## Application

Owner, Administrator, and Sales Manager roles with an operational Client 360 projection receive a
discoverable per-Client onboarding route. The guide creates relationship context, assigns an active
catalog Service, sets an eligible delivery owner, activates the Client Service, defines and
activates delivery cadence, and explicitly materializes first work. Activation surfaces omit
pause, end, and retirement controls so onboarding cannot accidentally perform terminal operations.
Unsupported roles, invalid locators, inaccessible Clients, and failed authoritative reads resolve
to the existing coarse not-found boundary.

Zero Occurrences remains a materialization fact, never a health or automation claim. Completion
links operators to the Command Center and Client 360, where the same authoritative evidence is
visible without UUID disclosure.

## Acceptance

Focused component and route coverage proves stage derivation, role gating, coarse failures, and
activation-only control composition. A dedicated Chromium journey creates an isolated Organization,
Service Definition, Client, primary Contact and Location, active Client Service, weekly Obligation,
and materialized Occurrences, then verifies Command Center and Client 360 agreement and tenant-safe
fixture cleanup.

## Next

Build Client Requests and approvals as an Organization-scoped capability with deliberate ownership,
status transitions, attention, and replay-safe commands. Reuse Client 360 and Human Tasks where
their accepted contracts fit; do not infer client-facing identity or external access.
