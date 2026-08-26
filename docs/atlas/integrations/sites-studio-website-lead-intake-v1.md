# Sites Studio to Atlas Website Lead Delivery Contract V1

Status: accepted sender contract for a future Sites Studio implementation. This document does not
claim that Sites Studio persistence, signing, delivery, retry, or operator UI has been implemented.

## Protocol

The environment-specific Atlas base URL is provisioned out of band. Send:

- Endpoint: `POST /api/trusted-intake/website-leads`
- Content type: exactly `application/json` with no parameters
- Signature algorithm: Ed25519 detached signature
- Signature version: `atlas-ed25519-v1`
- Payload schema version: `atlas.website-lead.v1`
- Hard body ceiling: 32,768 bytes

Every request has exactly these integration headers:

| Header | Value |
| --- | --- |
| `x-atlas-signature-version` | `atlas-ed25519-v1` |
| `x-atlas-source` | Atlas-provisioned `wli1_` key |
| `x-atlas-signed-at` | Current UTC instant in ISO 8601 `Z` form |
| `x-atlas-signature` | Canonical base64 of the 64-byte Ed25519 signature |

The signature input is the UTF-8 bytes of this prefix followed immediately by the exact transmitted
body bytes:

```text
atlas-ed25519-v1\n
{source_key}\n
{signed_at_header}\n
{raw_request_body}
```

The newline after `signed_at_header` is part of the prefix. There is no newline inserted after the
body. Sites Studio must persist one finalized raw body byte sequence and sign and transmit those
same bytes. It must not parse, reformat, normalize, reorder, or reserialize JSON between signing and
transmission.

Atlas accepts a platform-configured replay window from 60 through 900 seconds and allows at most 60
seconds of future clock skew. The sender should sign immediately before each attempt and use the same
persisted body with a fresh `signed_at` and fresh signature when retrying. `occurred_at` identifies
the form event and does not change on retry. Atlas accepts `occurred_at` from 90 days before through
5 minutes after receipt.

## Provisioning

Atlas platform operations create and control the source registration. It binds one source to one
Atlas Organization, an optional exact Client, the expected external system/site/form references, one
active managed-service relationship with Sales scope, one eligible routing assignment, schema
version, public key, replay window, body limit, and follow-up interval. The body never carries an
Atlas Organization, Client, provider, relationship, assignment, owner, role, or entitlement.

Sites Studio generates and retains the Ed25519 private key in its deployment secret facility. Atlas
receives only the raw 32-byte public key. The source key, accepted references, policy limits, and
Atlas base URL are configuration, not form input. Key rotation requires coordinated Atlas source
provisioning before the sender switches keys. An inactive source or invalid key is intentionally
indistinguishable from an unknown source.

## Payload

The top-level value is one strict JSON object. Extra keys, files, arbitrary nesting, and non-string
metadata values are rejected.

| Field | Required | Contract |
| --- | --- | --- |
| `schema_version` | yes | Exactly `atlas.website-lead.v1`; max 64 code points |
| `source_submission_id` | yes | Stable per form submission; `[A-Za-z0-9][A-Za-z0-9._:-]{0,127}` |
| `occurred_at` | yes | Parseable timestamp; retained unchanged across retries |
| `site_reference` | yes | Provisioned site reference; 1-160 code points |
| `form_reference` | conditional | Must match provisioned form presence/value; 1-120 code points |
| `contact_name` | yes | 1-160 code points |
| `business_name` | no | 1-160 code points when present |
| `email` | conditional | 1-320 code points; simple address shape; normalized lowercase |
| `phone` | conditional | 7-40 characters; optional `+`, digits, spaces, `() .-` |
| `message` | no | 1-2,000 Unicode code points when present |
| `primary_service_code` | no | Active target-Organization code; `[a-z][a-z0-9_]{0,63}` |
| `additional_service_interest_codes` | no | At most five unique active codes; excludes primary |
| `contact_permission` | yes | `email`, `phone`, or `email_and_phone`; matching contact fields required |
| `consent_reference` | no | 1-160 code points when present |
| `source_metadata` | no | At most eight `[a-z][a-z0-9_]{0,31}` keys with string values of 1-160 code points |

At least one supported contact method is required. Atlas NFKC-normalizes and trims all accepted text,
counts Unicode code points, lowercases email and Service codes, sorts additional Service codes and
metadata keys, and compares normalized payloads for replay. Do not send blank optional strings.
Control/format characters, HTML delimiters, credential-like values, tokens, secrets, and
payment-card-like content are rejected. Sites Studio remains responsible for privacy notice,
consent capture, CAPTCHA, form validation, spam defense, and source-side throttling.

The configured body limit is between 1,024 and 32,768 bytes and may be lower than the hard ceiling.
Sites Studio must enforce its provisioned limit before enqueueing.

## Results

All JSON responses are private-cache-disabled and intentionally omit Lead IDs, source IDs, routing
identifiers, database details, and sensitive input.

| Status | Body | Sender meaning |
| --- | --- | --- |
| `201` | `{"status":"accepted","receipt":"wlr1_..."}` | Delivered; persist opaque receipt |
| `200` | `{"status":"replayed","receipt":"wlr1_..."}` | Delivered; receipt must equal established receipt |
| `409` | `{"error":"The submission conflicts with an earlier delivery."}` | Terminal identity conflict; operator action |
| `400` | `{"error":"The submission is invalid."}` | Permanent payload defect |
| `401` | `{"error":"The submission could not be verified."}` | Terminal verification/configuration defect |
| `405` | empty body and `Allow: POST` | Permanent method defect |
| `413` | `{"error":"The submission is too large."}` | Permanent body-size defect |
| `415` | `{"error":"The content type is not supported."}` | Permanent content-type defect |
| `422` | `{"error":"The submission schema is not supported."}` | Permanent schema/configuration mismatch |
| `503` | `{"error":"Intake is temporarily unavailable."}` | Retriable Atlas/configuration outage |

Network failures, timeouts, HTTP `408`, `425`, `429`, and other `5xx` responses are retriable.
Treat other undocumented responses as terminal pending operator review; do not guess that an
ambiguous attempt failed before mutation. A `401` may result from clock skew, but automated repeated
delivery is unsafe until clock and provisioning are corrected.

## Durable Outbox

Sites Studio must transactionally persist the form submission and one outbox item before reporting
local acceptance. The item owns a source-scoped stable `source_submission_id`, immutable semantic
payload, finalized raw UTF-8 body, source configuration version, attempt count, next-attempt time,
safe failure class, Atlas receipt, and delivery state. The private key is referenced from deployment
secrets and is never stored in the outbox row.

Delivery is at least once. Only `201` and `200` move an item to `delivered`. A retry signs the
same stored body with a current `signed_at`; it never creates a new submission ID. Use exponential
backoff with full jitter, beginning near 5 seconds and capped at 15 minutes. Preserve retries across
process restarts and continue until delivery, a permanent response, or an explicit operator action.
Do not infer failure from a timeout and create a replacement submission; retry the same identity.

The V1 delivery states are `pending`, `attempting`, `retry_wait`, `delivered`,
`conflict`, and `failed_permanent`. Claim attempts with a lease or equivalent concurrency
control so one item is not actively sent by multiple workers. A crashed or expired attempt returns
to `retry_wait`. Store the first and latest attempt times and the opaque receipt, but never an
Atlas internal identifier.

## Operations And Privacy

Operator views must show source/site/form labels, submission reference safe for operations, state,
attempt count, timestamps, next retry, safe response class, and a remediation category. They must
surface prolonged retry, `conflict`, and `failed_permanent` states; silent terminal drops are not
allowed. Do not expose contact data in queue listings when state and a safe reference are enough.

Never log or expose the private key, public key material, detached signature, authorization or
integration headers, exact raw body, message, email, phone, consent evidence, Atlas receipt outside
authorized operations, source registry identifiers, database errors, or stack traces. Metrics use
bounded state/status categories only. Redacted diagnostics may include contract version, site/form
labels, attempt count, body byte count, timing, and safe failure class.

## Test Vectors

Machine-readable fictional vectors are in
`docs/atlas/integrations/sites-studio-website-lead-intake-v1.vectors.json`. They intentionally
contain only a public verification key, fixed message hashes, and detached signatures; no private
key or seed is committed. The fixed timestamp requires a test clock of
`2026-08-26T16:00:30.000Z`; production senders must use current time.
