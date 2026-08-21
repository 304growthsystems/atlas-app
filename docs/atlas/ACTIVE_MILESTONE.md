# Active Milestone: Client 360 Operational Summary V1

Status: completed by the milestone commit containing this document.

## Objective

Give operators one immediate, truthful view of each Client's relationship setup and current Service
delivery foundation without making them reconstruct it across Contacts, Locations, Services,
Obligations, and Occurrences.

## Authority and projection

`get_client_360_summary` derives all facts at read time under the selected-Organization Client
resolver, including the private Client Operations entitlement. It returns no Organization, Client,
Membership, Contact, Location, Service, Obligation, Occurrence, user, or operation identifier and
no names or resource details.

Owner, Administrator, Sales Manager, and the assigned Salesperson receive primary Contact and
Location readiness, current and Active Client Service counts, Active Obligations on Active Client
Services, and open materialized Occurrences on those Obligations. Finance receives only current and
Active Client Service counts already available through its accepted commercial projection.
Designer and external roles receive no summary; an unassigned Salesperson receives no Client
existence oracle.

## Operator experience

The existing Client detail workspace now opens with a Client 360 panel. It names missing primary
relationship resources and presents current Service delivery counts before the detailed records and
controls below. Finance sees an explicit commercial-only panel instead of hidden-value indicators.

Open Occurrence totals include only currently materialized records for Active Obligations on Active
Client Services. Atlas explicitly states that zero is not a complete-health claim. The summary is
not persisted and changes immediately when authoritative Contact or Occurrence state changes.

## Acceptance

Focused application coverage proves exact DTO parsing, role-shape rejection, safe query redaction,
operational and commercial rendering, no health overclaim, partial-result containment, and Client
page composition. pgTAP proves exact identifier-free shape, privileges, tenant and assignment scope,
role projection, missing-Client coarsening, private entitlement recheck, and live derivation after
controlled Contact archival and Occurrence satisfaction.

The accepted recurring Service Chromium journey now proves the Client 360 transition from zero to
two to one tracked open Occurrences while preserving the existing completion and next-work evidence.

Final validation passed 108 Vitest files with 3,150 tests, 60 pgTAP files with 5,771 assertions,
ESLint, TypeScript, production build, `git diff --check`, the general, Artwork, Renewal, Membership,
and Service Catalog concurrency gates, and all 14 accepted Chromium journeys. A final clean reset
reapplied the complete migration chain after browser acceptance.

## Next

Build a guided Client onboarding and Service activation path from these authoritative facts. It
should point authorized operators to the next existing control without persisting a duplicate
checklist, granting authority through links, or claiming that setup completeness proves delivery
health.
