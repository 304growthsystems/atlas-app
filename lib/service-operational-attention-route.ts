import "server-only";

import type { ServiceOperationalAttention } from "@/lib/service-operational-attention";
import { isCanonicalUuid } from "@/lib/validation";

export type ServiceOperationalAttentionRoute = {
  href: string;
  label: "Review Obligation" | "Manage Timezone";
};

export function getServiceOperationalAttentionRoute(
  attention: Pick<
    ServiceOperationalAttention,
    "actionCode" | "canAct" | "conditionCode" | "navigation" | "subject"
  >,
): ServiceOperationalAttentionRoute | null {
  if (attention.conditionCode === "service_operational_timezone_invalid"
    && attention.actionCode === "service_configuration_review"
    && attention.canAct) {
    return {
      href: "/organizations/settings#timezone",
      label: "Manage Timezone",
    };
  }

  if (attention.actionCode !== "service_obligation_review"
    || attention.subject.type !== "service_obligation_occurrence") {
    return null;
  }

  const { clientId, clientServiceId, serviceObligationId } =
    attention.navigation;
  if (!isCanonicalUuid(clientId)
    || !isCanonicalUuid(clientServiceId)
    || !isCanonicalUuid(serviceObligationId)) {
    return null;
  }

  return {
    href: `/clients/${clientId}/services/${clientServiceId}/obligations/${serviceObligationId}`,
    label: "Review Obligation",
  };
}
