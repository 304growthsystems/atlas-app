# Active Milestone: Renewal Reservation Linkage V1

Status: completed by the milestone commit containing this document.

## Objective

Carry a deliberate renewal Opportunity from completed Campaign history into the established
slot-reservation and paid-sale workflow without creating a duplicate Opportunity, changing
unselected sales work, or copying prior lifecycle evidence.

## Authoritative contract

The existing four-argument reservation RPC remains the general no-context path. It creates a new
Opportunity only when PostgreSQL confirms that no eligible active Opportunity exists for the
Advertiser and target Campaign. A separate replay-safe overload accepts opaque Opportunity and
Advertiser keys plus an operation identity. It locks and revalidates the actor Profile and Membership, active assignee,
Advertiser, selling Campaign, available slot, category compatibility, and selected Opportunity
before creating one Placement and advancing that exact renewal Opportunity to `reserved`.

Owners, Administrators, and Sales Managers may select Organization-scoped eligible Opportunities.
Salespeople may read and reserve only their assigned eligible Opportunity; they cannot use the
general reservation path. PostgreSQL enforces at most one active Placement per renewal Opportunity
without changing the accepted multi-slot general-sale model.
Unselected Opportunities remain unchanged, and immutable source Campaign/Placement lineage remains
terminal.

Selected reservation operations use a private immutable replay ledger and request fingerprint.
Exact retries return the historical success, changed reuse conflicts, and competing reservations
cannot attach the Opportunity or slot twice. The private helper, ledger, and unredacted legacy sale
projection are not executable or readable by application roles.

## Operator experience

An active renewal Opportunity now opens Campaign selection using only opaque references. Reserved
Pipeline work resolves one opaque Campaign navigation key server-side to continue the exact sale.
The
target Campaign reservation form preselects exactly one eligible Opportunity, requires explicit
human selection when several are eligible, and explains that alternatives remain unchanged. When
none are eligible, the established direct-reservation behavior remains available.

After reservation, Pipeline shows that work has entered the Campaign sale workflow. The Campaign
page exposes sale pricing needed to reserve but PostgreSQL strips printing and postage cost inputs
from Sales Manager and Salesperson projections. Existing payment, confirmation, Artwork,
production, fulfillment, and closeout workflows remain the next authoritative steps.

## Acceptance

Focused pgTAP proves zero/one/many behavior, selected-Organization and role isolation, assigned
Salesperson scope, stale/foreign/mismatched rejection, exact replay, immutable evidence, unique
active Placement linkage, unselected preservation, source-history isolation, and financial
redaction. The dedicated harness races competing renewal creation, renewal creation against a
general reservation, and competing selected reservations while proving lock-order safety and
cleanup.

Real Chromium acceptance starts from a completed Campaign, creates the renewal Opportunity, opens
the target Campaign through opaque navigation, reserves the target slot against that same lineage,
and creates the new Placement's payment requirement. The source sale stays completed and no prior
Artwork or financial evidence is copied.

## Out of scope

No automatic Opportunity merge or loss transition, multi-Placement package-sale redesign,
historical evidence copy, second reservation architecture, external renewal automation, or broader
Pipeline taxonomy was introduced.
