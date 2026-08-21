import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { isCanonicalUuid } from "@/lib/validation";

const ROW_KEYS = [
  "projection",
  "service_delivery_enabled",
  "has_primary_contact",
  "has_primary_location",
  "current_service_count",
  "active_service_count",
  "active_obligation_count",
  "open_occurrence_count",
] as const;

type ServiceEnabledFacts = {
  serviceDeliveryEnabled: true;
  currentServiceCount: number;
  activeServiceCount: number;
  activeObligationCount: number;
  openOccurrenceCount: number;
};

type ServiceDisabledFacts = {
  serviceDeliveryEnabled: false;
  currentServiceCount: null;
  activeServiceCount: null;
  activeObligationCount: null;
  openOccurrenceCount: null;
};

type OperationalBase = {
  projection: "operational";
  hasPrimaryContact: boolean;
  hasPrimaryLocation: boolean;
};

type OperationalSummary =
  | (OperationalBase & ServiceEnabledFacts)
  | (OperationalBase & ServiceDisabledFacts);

type CommercialBase = {
  projection: "commercial";
  hasPrimaryContact: null;
  hasPrimaryLocation: null;
  activeObligationCount: null;
  openOccurrenceCount: null;
};

type CommercialSummary = CommercialBase & (
  | Pick<ServiceEnabledFacts,
    "serviceDeliveryEnabled" | "currentServiceCount" | "activeServiceCount">
  | Pick<ServiceDisabledFacts,
    "serviceDeliveryEnabled" | "currentServiceCount" | "activeServiceCount">
);

export type Client360Summary = OperationalSummary | CommercialSummary;

function isCount(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0;
}

function exactRow(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const keys = Object.keys(value);
  return keys.length === ROW_KEYS.length
    && keys.every((key, index) => key === ROW_KEYS[index]);
}

function parseSummary(value: unknown): Client360Summary {
  if (!exactRow(value)
    || typeof value.service_delivery_enabled !== "boolean") {
    throw new ApplicationQueryError("Client 360 summary");
  }
  const serviceEnabled = value.service_delivery_enabled;
  if (serviceEnabled) {
    if (!isCount(value.current_service_count)
      || !isCount(value.active_service_count)
      || value.active_service_count > value.current_service_count) {
      throw new ApplicationQueryError("Client 360 summary");
    }
  } else if (value.current_service_count !== null
    || value.active_service_count !== null
    || value.active_obligation_count !== null
    || value.open_occurrence_count !== null) {
    throw new ApplicationQueryError("Client 360 summary");
  }

  if (value.projection === "commercial") {
    if (value.has_primary_contact !== null
      || value.has_primary_location !== null
      || value.active_obligation_count !== null
      || value.open_occurrence_count !== null) {
      throw new ApplicationQueryError("Client 360 summary");
    }
    const base = {
      projection: "commercial",
      hasPrimaryContact: null,
      hasPrimaryLocation: null,
      activeObligationCount: null,
      openOccurrenceCount: null,
    } as const;
    return serviceEnabled ? {
      ...base,
      serviceDeliveryEnabled: true,
      currentServiceCount: value.current_service_count as number,
      activeServiceCount: value.active_service_count as number,
    } : {
      ...base,
      serviceDeliveryEnabled: false,
      currentServiceCount: null,
      activeServiceCount: null,
    };
  }

  if (value.projection !== "operational"
    || typeof value.has_primary_contact !== "boolean"
    || typeof value.has_primary_location !== "boolean"
    || (serviceEnabled && (!isCount(value.active_obligation_count)
      || !isCount(value.open_occurrence_count)))) {
    throw new ApplicationQueryError("Client 360 summary");
  }
  const base = {
    projection: "operational",
    hasPrimaryContact: value.has_primary_contact,
    hasPrimaryLocation: value.has_primary_location,
  } as const;
  return serviceEnabled ? {
    ...base,
    serviceDeliveryEnabled: true,
    currentServiceCount: value.current_service_count as number,
    activeServiceCount: value.active_service_count as number,
    activeObligationCount: value.active_obligation_count as number,
    openOccurrenceCount: value.open_occurrence_count as number,
  } : {
    ...base,
    serviceDeliveryEnabled: false,
    currentServiceCount: null,
    activeServiceCount: null,
    activeObligationCount: null,
    openOccurrenceCount: null,
  };
}

export async function loadClient360Summary(
  clientId: string,
): Promise<Client360Summary | null> {
  if (!isCanonicalUuid(clientId)) {
    throw new ApplicationQueryError("Client 360 summary");
  }
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "Client 360 summary",
    await (supabase as unknown as {
      rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
        data: unknown;
        error: unknown;
      }>;
    }).rpc("get_client_360_summary", {
      p_org_id: organizationId,
      p_client_id: clientId,
    }),
    1,
  );
  return rows.length === 0 ? null : parseSummary(rows[0]);
}
