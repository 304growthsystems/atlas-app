import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import type { ServiceOperationalAttention } from "@/lib/service-operational-attention";
import { getServiceOperationalAttentionRoute } from "@/lib/service-operational-attention-route";

const clientId = "20000000-0000-4000-8000-000000000001";
const clientServiceId = "30000000-0000-4000-8000-000000000001";
const obligationId = "40000000-0000-4000-8000-000000000001";

function attention(
  overrides: Partial<ServiceOperationalAttention> = {},
): ServiceOperationalAttention {
  return {
    attentionKey: `soa1_${"a".repeat(64)}`,
    correlationKey: `cc1_${"a".repeat(64)}`,
    urgencyWindow: "immediate",
    conditionCode: "service_occurrence_overdue",
    severity: "action_required",
    queueScope: "organization",
    subject: {
      type: "service_obligation_occurrence",
      id: "50000000-0000-4000-8000-000000000001",
    },
    navigation: { clientId, clientServiceId, serviceObligationId: obligationId },
    display: {
      title: "Monthly review is overdue",
      detail: "Atlas Client · Website Care · scheduled 2026-08-12",
    },
    scheduledOn: "2026-08-12",
    daysRelative: -2,
    activeTaskHandoff: null,
    actionCode: "service_obligation_review",
    canAct: true,
    ...overrides,
  };
}

describe("Service Operational Attention route mapping", () => {
  it("maps the closed Obligation action to its parent-bound detail route", () => {
    expect(getServiceOperationalAttentionRoute(attention())).toEqual({
      href: `/clients/${clientId}/services/${clientServiceId}/obligations/${obligationId}`,
      label: "Review Obligation",
    });
  });

  it("maps actionable timezone configuration to the selected Organization settings", () => {
    expect(getServiceOperationalAttentionRoute(attention({
      conditionCode: "service_operational_timezone_invalid",
      severity: "critical",
      subject: {
        type: "organization_configuration",
        id: "70000000-0000-4000-8000-000000000001",
      },
      navigation: { clientId: null, clientServiceId: null, serviceObligationId: null },
      scheduledOn: null,
      daysRelative: null,
      actionCode: "service_configuration_review",
    }))).toEqual({
      href: "/organizations/settings#timezone",
      label: "Manage Timezone",
    });
  });

  it("keeps unauthorized timezone configuration blocked", () => {
    expect(getServiceOperationalAttentionRoute(attention({
      conditionCode: "service_operational_timezone_invalid",
      severity: "critical",
      subject: {
        type: "organization_configuration",
        id: "70000000-0000-4000-8000-000000000001",
      },
      navigation: { clientId: null, clientServiceId: null, serviceObligationId: null },
      scheduledOn: null,
      daysRelative: null,
      actionCode: "service_configuration_review",
      canAct: false,
    }))).toBeNull();
  });

  it("keeps a safe read destination when mutation authority is absent", () => {
    expect(getServiceOperationalAttentionRoute(attention({ canAct: false })))
      .toEqual(expect.objectContaining({ label: "Review Obligation" }));
  });

  it.each([
    ["clientId", { clientId: null, clientServiceId, serviceObligationId: obligationId }],
    ["clientServiceId", { clientId, clientServiceId: "not-a-uuid", serviceObligationId: obligationId }],
    ["serviceObligationId", { clientId, clientServiceId, serviceObligationId: null }],
  ])("fails closed when %s is absent or malformed", (_field, navigation) => {
    expect(getServiceOperationalAttentionRoute(attention({ navigation }))).toBeNull();
  });

  it("fails closed for unknown action codes", () => {
    expect(getServiceOperationalAttentionRoute(attention({
      actionCode: "open_external_url" as ServiceOperationalAttention["actionCode"],
    }))).toBeNull();
  });
});
