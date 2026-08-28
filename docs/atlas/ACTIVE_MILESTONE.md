# Active Milestone: Client Action Notifications V1

Status: completed by the implementation and documentation commit containing this record.

## Objective

Reduce reliance on memory for the first high-value Client and 304 actions without creating a second
workflow aggregate or claiming an external delivery channel.

## Capability

Atlas now provides an in-application Notifications workspace for Client Requests awaiting a Client
response, Client responses awaiting the exact assigned provider operator, and the latest finalized
or corrected Client Service Report. Notification issuance is derived from immutable Request and
Report events and current aggregate state. The only persisted notification state is recipient read
or terminal dismissal awareness, its immutable transition events, and exact operation replay
evidence.

Recipients are resolved from the authenticated actor's selected Organization, current active
Owner/Administrator membership, or exact active provider relationship and individual assignment
with `client_requests` scope. Every transition and destination entry revalidates and locks current
recipient authority and source state. Provider entry switches to only the exact managed Client on
the server. Browser input supplies no Organization, role, assignment, source record, or destination
authority, and the client payload omits destination metadata.

## Semantics

Unread becomes read monotonically and read or unread may be terminally dismissed. Dismissal removes
awareness only; it never completes underlying work. Exact replay returns established evidence,
changed replay conflicts, stale versions fail, and concurrent read/dismiss permits one winner with
zero loser residue. Current-state filtering removes Request notifications after response or
resolution and suppresses obsolete Report revisions.

Issued timestamps are immutable UTC event evidence. V1 makes no urgency claim; Client-local due and
overdue truth remains in the existing Command Center. Restricted Request titles, notes, contact
data, financial data, raw identifiers, and correlation/source keys are not presented. An empty
inbox means only that no current notification awareness is visible; it is not workflow-health or
all-clear evidence. Atlas has not sent email or SMS.

## Database

Migration `202609110001_client_action_notifications_v1.sql` adds three private RLS-enabled tables:
recipient receipts, immutable receipt events, and immutable operation evidence. Public tables have
no direct application-role privileges or permissive policies. Authenticated access is limited to
three security-definer RPCs for the bounded projection, receipt transition, and server-resolved
destination. Existing Request and Report aggregates and Command Center projections remain
authoritative and unchanged.

## Validation

Validation passes ESLint, standalone TypeScript, all 187 Vitest files with 3,928 tests, production
build, zero-vulnerability audit, a clean local Supabase reset, all 84 pgTAP files with 6,911
assertions, all 18 concurrency harnesses, and complete Chromium 23/23 in 4.8 minutes. Focused
notification coverage passes 83 application tests and 167 Request/Report database assertions. The
independent Auth, Organization, notification receipt, notification event, notification operation,
and Storage residue query is `0|0|0|0|0|0`; `git diff --check` passes.

## Remaining Risks

V1 has no badge count outside the workspace, push channel, email, SMS, retry queue, provider receipt,
or delivery-failure monitoring. An external provider contract must be separately designed around
consent, recipient addressing, durable outbox attempts, idempotency, provider correlation,
suppression, redaction, and truthful delivery states before Atlas may claim any external send.

## Next

Provision and authorize a hosted-preview environment, then rerun the accepted controlled-pilot
journey there before inviting a real Client. Production remains separately human-gated.
