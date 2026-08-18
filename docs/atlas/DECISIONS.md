# Atlas Engineering Decisions

Use this log for cross-cutting engineering/product direction not already governed by
[Founder Decisions](../FOUNDER_DECISIONS.md). Add dated entries; never rewrite historical
decisions silently. Domain policy still belongs in the founder decision log.

## 2026-08-18: Atlas is the 304 Growth Systems operator system

Atlas prioritizes actionable operational decisions for one operator managing many 304
Growth Systems clients. Reporting supports action; decorative dashboard analytics do
not define the product.

## 2026-08-18: Attention is derived, not duplicate workflow state

Operator Command Center items should extend existing role-safe attention/read models
and derive from authoritative workflow evidence. Persist new state only when the domain
cannot safely express the required fact and a separately reviewed contract justifies it.
This complements FD-020 in [Founder Decisions](../FOUNDER_DECISIONS.md).

## 2026-08-18: Sites Studio remains separate

Atlas Sites Studio is a separate repository and product. Atlas must not absorb its
editing, publishing, schema, or roadmap concerns. Future interoperability requires an
explicit stable integration contract and its own approved milestone.

## 2026-08-18: Autonomous milestone ownership

Within approved scope, the lead agent owns implementation through local commit,
including delegation, review, repair, and validation. Human interruption is reserved
for the narrow [stop conditions](ENGINEERING_STANDARD.md#stop-conditions), not ordinary
engineering failures.
