# Active Milestone: Managed Lead Portfolio Attention V1

Status: completed by the product commit containing this document.

## Objective

Project authoritative managed-lead work into the provider-context Managed Client Portfolio so an
authorized 304 operator can find current Sales attention without opening every managed Client.

## Decision

The Portfolio reads one bounded PostgreSQL projection under the current provider Organization.
Active relationship, individual assignment, Sales scope on both, archived execution lineage,
effective role, assignee validity, Client status, and Client timezone are revalidated before a row
or completeness claim is returned. Direct Client actors are denied; operators with managed work but
no current Sales assignment receive an explicit non-applicable result rather than a false zero.

Attention is derived from immutable lead state and contact-attempt transitions. Every untouched new
lead is actionable; overdue first contact, bounded upcoming/overdue follow-up, and qualified Sales
action are distinguished. Cards expose only managed Client, safe business label, sanitized source,
urgency, assigned operator, next date, and an actor-bound opaque entry key. Contact details, context
notes, operation evidence, Direct Mail, and identifiers remain absent.

## Acceptance

A clean Supabase reset applies the migration. Focused database coverage passes 29 pgTAP assertions,
including direct-Client denial, Salesperson row scope, timezone incompleteness, truncation, stranded
assignee detection, revocation, stale/forged entry, and exact context selection. Focused application
coverage passes 28 tests for strict DTO parsing, safe errors, filters, non-applicability, and healthy
semantics.

## Next

Add the exact role-projected managed-lead detail and immutable contact-attempt timeline, then align
Portfolio entry with that fail-closed destination.
