# Active Milestone: Service Delivery Playbooks V1

Status: completed by the product commit containing this document.

## Objective

Let authorized operators define a constrained, repeatable delivery standard for one Service and
launch a new Client Service without manually recreating its obligations and Client Requests.

## Decision

Playbooks are a private versioned configuration aggregate over the accepted Service, Client
Service, Obligation, and Client Request engines. Draft configuration is replaceable under an
expected revision. Activation makes the version immutable, retires the prior active version, and
never rewrites an existing Client Service. Editing an active Playbook therefore creates the next
draft version.

Application is one PostgreSQL transaction. It revalidates selected Organization, active Service,
Client, explicit eligible Owner or Administrator, active Playbook revision, delegated Service
Delivery authority, and Client Request scope where Request templates exist. It then creates and
activates the Client Service, creates and activates obligations, creates exact-lineage Requests,
and records immutable application, child-lineage, event, and operation evidence. Browser DTOs use
actor-bound opaque keys and never expose internal identifiers.

V1 supports one shared responsible role, explicit first-delivery date, one-time/weekly/monthly
obligations, required completion summaries, and one-shot Client Requests. Task templates,
per-obligation assignees, configurable evidence policies, recurrence-generating Requests, and
adoption by existing Client Services remain absent because their accepted engines do not yet
provide the necessary authority or effective-dated migration contracts.

## Acceptance

A clean Supabase reset, 74 focused pgTAP assertions, 45 focused application tests, TypeScript,
scoped ESLint, `git diff --check`, and the dedicated activation/application concurrency harness
pass. Coverage proves private-table authority, immutable active versions, strict template input,
exact and changed replay, stale revision denial, atomic rollback, duplicate prevention, missing
Request scope, revocation, wrong Organization, same-tick locks, safe redaction, and zero loser
residue.

## Next

Keep generic Client Request attachments parked until a private malware-scanned immutable upload
boundary exists. Build Client Activity Timeline V1 directly from accepted immutable evidence.
