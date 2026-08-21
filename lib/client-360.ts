import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { isCanonicalUuid } from "@/lib/validation";

const ROW_KEYS = [
  "projection",
  "has_primary_contact",
  "has_primary_location",
  "current_service_count",
  "active_service_count",
  "active_obligation_count",
  "open_occurrence_count",
] as const;

type OperationalSummary = {
  projection: "operational";
  hasPrimaryContact: boolean;
  hasPrimaryLocation: boolean;
  currentServiceCount: number;
  activeServiceCount: number;
  activeObligationCount: number;
  openOccurrenceCount: number;
};

type CommercialSummary = {
  projection: "commercial";
  hasPrimaryContact: null;
  hasPrimaryLocation: null;
  currentServiceCount: number;
  activeServiceCount: number;
  activeObligationCount: null;
  openOccurrenceCount: null;
};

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
    || !isCount(value.current_service_count)
    || !isCount(value.active_service_count)
    || value.active_service_count > value.current_service_count) {
    throw new ApplicationQueryError("Client 360 summary");
  }

  if (value.projection === "commercial") {
    if (value.has_primary_contact !== null
      || value.has_primary_location !== null
      || value.active_obligation_count !== null
      || value.open_occurrence_count !== null) {
      throw new ApplicationQueryError("Client 360 summary");
    }
    return {
      projection: "commercial",
      hasPrimaryContact: null,
      hasPrimaryLocation: null,
      currentServiceCount: value.current_service_count,
      activeServiceCount: value.active_service_count,
      activeObligationCount: null,
      openOccurrenceCount: null,
    };
  }

  if (value.projection !== "operational"
    || typeof value.has_primary_contact !== "boolean"
    || typeof value.has_primary_location !== "boolean"
    || !isCount(value.active_obligation_count)
    || !isCount(value.open_occurrence_count)) {
    throw new ApplicationQueryError("Client 360 summary");
  }
  return {
    projection: "operational",
    hasPrimaryContact: value.has_primary_contact,
    hasPrimaryLocation: value.has_primary_location,
    currentServiceCount: value.current_service_count,
    activeServiceCount: value.active_service_count,
    activeObligationCount: value.active_obligation_count,
    openOccurrenceCount: value.open_occurrence_count,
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
