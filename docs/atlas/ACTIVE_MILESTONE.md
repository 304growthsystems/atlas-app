# Active Milestone: Organization Onboarding Integrity V1

Status: completed by the milestone commit containing this document.

## Objective

Require deliberate Organization timezone configuration during first-run setup, preserve legacy
Organizations without rewriting their timezone, and prevent Atlas from reporting a healthy
workspace until the selected Organization's current IANA timezone has authoritative confirmation
evidence.

## Authoritative contract

New onboarding uses one transactional PostgreSQL command to validate the exact IANA timezone,
create the Organization and Owner Membership, select the Organization, record confirmation, and
write safe creation evidence. The legacy one-argument command remains available for compatibility
and creates an unconfirmed Organization rather than inventing evidence.

Owner and Administrator settings reads expose only the selected Organization's timezone,
confirmation state, and opaque render-time context key. The confirmation-aware update command
locks the active Profile and Organization, rejects stale selection/timezone/confirmation state,
preserves exact replay, and records one immutable confirmation or update event. A later timezone
change clears stale confirmation automatically.

## Operator experience

Auth-only users now enter a dedicated first-run form that requires both Organization name and IANA
timezone. Invalid database timezone rejection retains safe values. Owner and Administrator
navigation exposes Organization Settings, where legacy values can be confirmed unchanged or
deliberately updated.

An unconfirmed valid timezone produces one critical Command Center item. Owners and Administrators
receive an actionable settings path; other internal roles receive coarse, non-actionable setup
copy. The item participates in the existing configuration correlation family, receives first
priority at the attention limit, and prevents complete-window healthy semantics until resolved.
Date-relative workflow urgency and scheduled Service attention remain suppressed while
unconfirmed; durable non-date workflow blockers and Task follow-up remain visible.

## Acceptance

The real Chromium first-run journey provisions an Auth-only local user, signs in, proves invalid
PostgreSQL timezone rejection and value retention, creates a confirmed Organization, observes a
healthy empty Command Center, discovers Organization Settings, and verifies the confirmed value.
The local Owner fixture also uses explicit timezone onboarding. Runtime credentials remain local,
ignored, server-only, and absent from Playwright.

## Out of scope

No generic onboarding framework, ownership-transfer policy, membership invitation redesign,
browser-authoritative timezone list, or destructive legacy data rewrite was introduced.
