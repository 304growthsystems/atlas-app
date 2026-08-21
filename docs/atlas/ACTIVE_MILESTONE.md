# Active Milestone: Client Core Boundary Split V1

Status: completed by the milestone commit containing this document.

## Objective

Make Client identity, account ownership, Contacts, Locations, and safe Client 360 relationship
context available to every authorized internal Organization without requiring optional Service
Delivery.

## Authority

PostgreSQL still resolves the authenticated user's active selected Organization and role for every
Client Core command and read. The `client_operations` entitlement now controls only Service
Catalog, Client Services, obligations, occurrences, guided onboarding, Service attention, and
service-linked Tasks. Direct Mail retains its independent private entitlement.

## Application

Clients remains available to accepted roles when Service Delivery is disabled. Client detail
composes Core reads only, omits Service sections and onboarding actions, and renders relationship
readiness without manufacturing zero-valued Service facts. Service routes fail through the coarse
not-found boundary.

## Acceptance

Database, application, and Chromium coverage proves Core access without the module, nullable
unavailable Service facts, selected-Organization switching, forged Service denial, service-linked
Task filtering, and unchanged Direct Mail authority.

## Next

Build Client Requests and approvals as a distinct Organization-scoped aggregate with authoritative
lifecycle, sensitivity, ownership, attention, immutable evidence, and optional Task handoff.
