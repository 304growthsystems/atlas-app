import "server-only";

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError, requireQueryArrayData } from "@/lib/query";
import { isCanonicalUuid } from "@/lib/validation";

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

export type AdvertiserListRow = {
  id: string;
  name: string;
  category: string;
  status: string;
  canManage: boolean;
};

export type AdvertiserDetailData = {
  advertiser: {
    id: string; name: string; category: string; status: string;
    created_at: string; updated_at: string;
  };
  contact: { name: string; email: string | null; phone: string | null } | null;
  location: {
    address_line_1: string; address_line_2: string | null;
    city: string; state: string; postal_code: string;
  } | null;
  opportunities: Array<{ id: string; stage: string; campaign_id: string | null }>;
  placements: Array<{
    id: string; status: string; campaign_id: string;
    campaign_slot_id: string; sale_price_cents: number;
  }>;
};

export type AdvertiserEditData = {
  advertiser: { id: string; name: string; category: string; status: string };
  contact: { name: string; email: string | null; phone: string | null };
  location: {
    address_line_1: string; address_line_2: string | null;
    city: string; state: string; postal_code: string;
  };
};

export type CampaignAdvertiserOption = { id: string; name: string };
export type CampaignPlacementProjection = {
  id: string;
  campaign_slot_id: string;
  sale_price_cents: number | null;
  status: string;
  advertisers: { name: string };
  opportunities: { stage: string };
};

export type AdvertisingReportMetrics = {
  totalAdvertisers: number;
  activeAdvertisers: number;
  reservedRevenueCents: number | null;
  opportunityStages: Record<string, number>;
};

export type CampaignReportMetrics = {
  activeCampaigns: number;
  sellingCampaigns: number;
  totalSlots: number;
  availableSlots: number;
  reservedSlots: number;
  estimatedRevenueCents: number | null;
  estimatedCostCents: number | null;
};

function object(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown> : null;
}

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  const row = object(value);
  return row !== null && Object.keys(row).length === keys.length
    && keys.every((key) => Object.hasOwn(row, key));
}

function text(value: unknown, max = 200): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= max;
}

function timestamp(value: unknown): value is string {
  return typeof value === "string" && Number.isFinite(Date.parse(value));
}

async function rpc(name: string, args: Record<string, unknown>, operation: string) {
  const { supabase, organizationId } = await getCurrentContext();
  const result = await (supabase as unknown as RpcClient).rpc(name, {
    p_org_id: organizationId,
    ...args,
  });
  if (result.error) {
    console.error("Supabase query failed", { operation });
    throw new ApplicationQueryError(operation);
  }
  return result.data;
}

export async function loadAdvertisers(): Promise<AdvertiserListRow[]> {
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "advertiser list",
    await (supabase as unknown as RpcClient).rpc("get_advertisers", {
      p_org_id: organizationId, p_status: "all", p_limit: 200,
    }),
    200,
  );
  return rows.map((value) => {
    if (!exact(value, ["advertiser_id", "name", "category", "status", "can_manage"])
      || !isCanonicalUuid(String(value.advertiser_id))
      || !text(value.name, 160) || !text(value.category, 80)
      || !["active", "archived"].includes(String(value.status))
      || typeof value.can_manage !== "boolean") {
      throw new ApplicationQueryError("advertiser list");
    }
    return {
      id: value.advertiser_id as string,
      name: value.name,
      category: value.category,
      status: value.status as string,
      canManage: value.can_manage,
    };
  });
}

function contact(value: unknown) {
  if (value === null) return null;
  if (!exact(value, ["name", "email", "phone"])
    || !text(value.name, 160)
    || !(value.email === null || typeof value.email === "string")
    || !(value.phone === null || typeof value.phone === "string")) return undefined;
  return value as AdvertiserDetailData["contact"];
}

function location(value: unknown) {
  if (value === null) return null;
  if (!exact(value, ["address_line_1", "address_line_2", "city", "state", "postal_code"])
    || !text(value.address_line_1) || !text(value.city, 100)
    || !text(value.state, 100) || !text(value.postal_code, 20)
    || !(value.address_line_2 === null || typeof value.address_line_2 === "string")) {
    return undefined;
  }
  return value as AdvertiserDetailData["location"];
}

export async function loadAdvertiserDetail(
  advertiserId: string,
): Promise<AdvertiserDetailData | null> {
  if (!isCanonicalUuid(advertiserId)) return null;
  const value = await rpc("get_advertiser_detail", {
    p_advertiser_id: advertiserId,
  }, "advertiser detail");
  if (value === null) return null;
  if (!exact(value, ["advertiser", "contact", "location", "opportunities", "placements"])) {
    throw new ApplicationQueryError("advertiser detail");
  }
  const advertiser = object(value.advertiser);
  const safeContact = contact(value.contact);
  const safeLocation = location(value.location);
  if (!advertiser || !exact(advertiser, ["id", "name", "category", "status", "created_at", "updated_at"])
    || advertiser.id !== advertiserId || !text(advertiser.name, 160)
    || !text(advertiser.category, 80) || !text(advertiser.status, 20)
    || !timestamp(advertiser.created_at) || !timestamp(advertiser.updated_at)
    || safeContact === undefined || safeLocation === undefined
    || !Array.isArray(value.opportunities) || !Array.isArray(value.placements)) {
    throw new ApplicationQueryError("advertiser detail");
  }
  const opportunities = value.opportunities.map((row) => {
    if (!exact(row, ["id", "stage", "campaign_id"])
      || !isCanonicalUuid(String(row.id)) || !text(row.stage, 40)
      || !(row.campaign_id === null || isCanonicalUuid(String(row.campaign_id)))) {
      throw new ApplicationQueryError("advertiser detail");
    }
    return row as AdvertiserDetailData["opportunities"][number];
  });
  const placements = value.placements.map((row) => {
    if (!exact(row, ["id", "status", "campaign_id", "campaign_slot_id", "sale_price_cents"])
      || !isCanonicalUuid(String(row.id)) || !text(row.status, 40)
      || !isCanonicalUuid(String(row.campaign_id))
      || !isCanonicalUuid(String(row.campaign_slot_id))
      || typeof row.sale_price_cents !== "number"
      || !Number.isSafeInteger(row.sale_price_cents) || row.sale_price_cents < 0) {
      throw new ApplicationQueryError("advertiser detail");
    }
    return row as AdvertiserDetailData["placements"][number];
  });
  return {
    advertiser: advertiser as AdvertiserDetailData["advertiser"],
    contact: safeContact,
    location: safeLocation,
    opportunities,
    placements,
  };
}

export async function loadAdvertiserEditContext(
  advertiserId: string,
): Promise<AdvertiserEditData | null> {
  if (!isCanonicalUuid(advertiserId)) return null;
  const value = await rpc("get_advertiser_edit_context", {
    p_advertiser_id: advertiserId,
  }, "advertiser edit");
  if (value === null) return null;
  if (!exact(value, ["advertiser", "contact", "location"])) {
    throw new ApplicationQueryError("advertiser edit");
  }
  const advertiser = object(value.advertiser);
  const safeContact = contact(value.contact);
  const safeLocation = location(value.location);
  if (!advertiser || !exact(advertiser, ["id", "name", "category", "status"])
    || advertiser.id !== advertiserId || !text(advertiser.name, 160)
    || !text(advertiser.category, 80) || !text(advertiser.status, 20)
    || !safeContact || !safeLocation) {
    throw new ApplicationQueryError("advertiser edit");
  }
  return {
    advertiser: advertiser as AdvertiserEditData["advertiser"],
    contact: safeContact,
    location: safeLocation,
  };
}

export async function loadCampaignAdvertiserOptions(): Promise<CampaignAdvertiserOption[]> {
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "campaign advertiser options",
    await (supabase as unknown as RpcClient).rpc("get_campaign_advertiser_options", {
      p_org_id: organizationId,
    }),
    1000,
  );
  return rows.map((row) => {
    if (!exact(row, ["advertiser_id", "name"])
      || !isCanonicalUuid(String(row.advertiser_id)) || !text(row.name, 160)) {
      throw new ApplicationQueryError("campaign advertiser options");
    }
    return { id: row.advertiser_id as string, name: row.name };
  });
}

export async function loadCampaignPlacementContext(
  campaignId: string,
): Promise<CampaignPlacementProjection[]> {
  if (!isCanonicalUuid(campaignId)) return [];
  const { supabase, organizationId } = await getCurrentContext();
  const rows = requireQueryArrayData(
    "campaign placement context",
    await (supabase as unknown as RpcClient).rpc("get_campaign_placement_context", {
      p_org_id: organizationId, p_campaign_id: campaignId,
    }),
    500,
  );
  return rows.map((row) => {
    if (!exact(row, ["placement_id", "campaign_slot_id", "sale_price_cents", "status", "advertiser_name", "opportunity_stage"])
      || !isCanonicalUuid(String(row.placement_id))
      || !isCanonicalUuid(String(row.campaign_slot_id))
      || !(row.sale_price_cents === null || (typeof row.sale_price_cents === "number"
        && Number.isSafeInteger(row.sale_price_cents) && row.sale_price_cents >= 0))
      || !text(row.status, 40) || !text(row.advertiser_name, 160)
      || !text(row.opportunity_stage, 40)) {
      throw new ApplicationQueryError("campaign placement context");
    }
    return {
      id: row.placement_id as string,
      campaign_slot_id: row.campaign_slot_id as string,
      sale_price_cents: row.sale_price_cents as number | null,
      status: row.status,
      advertisers: { name: row.advertiser_name },
      opportunities: { stage: row.opportunity_stage },
    };
  });
}

export async function loadAdvertisingReportMetrics(): Promise<AdvertisingReportMetrics> {
  const value = await rpc("get_advertising_report_metrics", {}, "advertising reports");
  if (!exact(value, ["total_advertisers", "active_advertisers", "reserved_revenue_cents", "opportunity_stages"])
    || typeof value.total_advertisers !== "number"
    || !Number.isSafeInteger(value.total_advertisers) || value.total_advertisers < 0
    || typeof value.active_advertisers !== "number"
    || !Number.isSafeInteger(value.active_advertisers) || value.active_advertisers < 0
    || value.active_advertisers > value.total_advertisers
    || !(value.reserved_revenue_cents === null
      || (typeof value.reserved_revenue_cents === "number"
        && Number.isSafeInteger(value.reserved_revenue_cents)
        && value.reserved_revenue_cents >= 0))) {
    throw new ApplicationQueryError("advertising reports");
  }
  const stages = object(value.opportunity_stages);
  if (!stages || !Object.values(stages).every((count) => typeof count === "number"
    && Number.isSafeInteger(count) && count >= 0)) {
    throw new ApplicationQueryError("advertising reports");
  }
  return {
    totalAdvertisers: value.total_advertisers,
    activeAdvertisers: value.active_advertisers,
    reservedRevenueCents: value.reserved_revenue_cents,
    opportunityStages: stages as Record<string, number>,
  };
}

export async function loadCampaignReportMetrics(): Promise<CampaignReportMetrics> {
  const value = await rpc("get_campaign_report_metrics", {}, "campaign reports");
  const keys = [
    "active_campaigns", "selling_campaigns", "total_slots", "available_slots",
    "reserved_slots", "estimated_revenue_cents", "estimated_cost_cents",
  ] as const;
  const count = (candidate: unknown): candidate is number => typeof candidate === "number"
    && Number.isSafeInteger(candidate) && candidate >= 0;
  const money = (candidate: unknown): candidate is number | null => candidate === null || count(candidate);
  if (!exact(value, keys)
    || !count(value.active_campaigns)
    || !count(value.selling_campaigns)
    || !count(value.total_slots)
    || !count(value.available_slots)
    || !count(value.reserved_slots)
    || !money(value.estimated_revenue_cents)
    || !money(value.estimated_cost_cents)
    || value.selling_campaigns > value.active_campaigns
    || value.available_slots > value.total_slots
    || value.reserved_slots > value.total_slots) {
    throw new ApplicationQueryError("campaign reports");
  }
  return {
    activeCampaigns: value.active_campaigns,
    sellingCampaigns: value.selling_campaigns,
    totalSlots: value.total_slots,
    availableSlots: value.available_slots,
    reservedSlots: value.reserved_slots,
    estimatedRevenueCents: value.estimated_revenue_cents as number | null,
    estimatedCostCents: value.estimated_cost_cents as number | null,
  };
}
