import "server-only";

import { notFound } from "next/navigation";

import { getCurrentContext } from "@/lib/auth";
import {
  loadCampaignAdvertiserOptions,
} from "@/lib/legacy-advertising-read-models";
import { ApplicationQueryError, requireQueryArrayData, requireQueryData } from "@/lib/query";
import { isCanonicalUuid } from "@/lib/validation";

export type CampaignDetailRecord = {
  id: string;
  name: string;
  territory: string;
  status: string;
  product_type: string;
  publication_date: string;
  mailing_quantity: number;
  configured_slot_count: number;
  standard_slot_price_cents: number | null;
  estimated_printing_cost_cents: number | null;
  estimated_postage_cost_cents: number | null;
  category_exclusivity_enabled: boolean;
  sales_deadline: string;
  artwork_deadline: string;
  proof_deadline: string;
  print_deadline: string;
  currency: string;
};

export type CampaignSlotRecord = {
  id: string;
  identifier: string;
  side_or_section: string;
  status: string;
  standard_price_cents: number | null;
};

export type CampaignAdvertiserOption = {
  id: string;
  name: string;
};

export type CampaignReservationOpportunity = {
  opportunityKey: string;
  advertiserRef: string;
  advertiserName: string;
  stage: string;
  assignedOwnerName: string;
  sourceCampaignName: string | null;
  isRenewal: boolean;
};

export type CampaignPlacementRecord = {
  id: string;
  campaign_slot_id: string;
  sale_price_cents: number | null;
  status: string;
  artwork_status: string;
  advertisers: { name: string } | Array<{ name: string }> | null;
  opportunities: { stage: string } | Array<{ stage: string }> | null;
  confirmation_state:
    | "eligible"
    | "payment_required"
    | "financial_review"
    | "state_changed"
    | "not_authorized"
    | "confirmed"
    | null;
};

export type CampaignDetailPageData = {
  campaign: CampaignDetailRecord;
  slots: CampaignSlotRecord[];
  advertisers: CampaignAdvertiserOption[];
  placements: CampaignPlacementRecord[];
  reservationOpportunities: CampaignReservationOpportunity[];
  membershipRole: string;
};

type RpcClient = {
  rpc: (name: string, args: Record<string, unknown>) => PromiseLike<{
    data: unknown;
    error: unknown;
  }>;
};

const campaignKeys = [
  "id", "name", "territory", "status", "product_type", "publication_date",
  "mailing_quantity", "configured_slot_count", "standard_slot_price_cents",
  "estimated_printing_cost_cents", "estimated_postage_cost_cents",
  "category_exclusivity_enabled", "sales_deadline", "artwork_deadline",
  "proof_deadline", "print_deadline", "currency",
] as const;
const slotKeys = [
  "id", "identifier", "side_or_section", "status", "standard_price_cents",
] as const;
const placementKeys = [
  "id", "campaign_slot_id", "sale_price_cents", "status", "advertiser_name",
  "artwork_status", "opportunity_stage", "confirmation_state",
] as const;
const confirmationStates = new Set([
  "eligible", "payment_required", "financial_review", "state_changed",
  "not_authorized", "confirmed",
]);
const reservationOpportunityKeys = [
  "opportunity_key", "advertiser_key", "advertiser_name", "stage",
  "assigned_owner_name", "source_campaign_name", "is_renewal",
] as const;
const reservationOpportunityKey = /^cc1_[0-9a-f]{64}$/u;
const eligibleReservationStages = new Set([
  "new_lead", "contacted", "follow_up", "interested", "proposal_sent",
  "renewal_due",
]);

function object(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

function exact(value: unknown, keys: readonly string[]): value is Record<string, unknown> {
  const row = object(value);
  return row !== null && Object.keys(row).length === keys.length
    && keys.every((key) => Object.hasOwn(row, key));
}

function text(value: unknown, max = 200): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= max;
}

function nonnegativeInteger(value: unknown): value is number {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
}

function nullableMoney(value: unknown): value is number | null {
  return value === null || nonnegativeInteger(value);
}

function parseCampaignDetail(value: unknown, campaignId: string): {
  campaign: CampaignDetailRecord;
  slots: CampaignSlotRecord[];
  placements: CampaignPlacementRecord[];
} | null {
  if (value === null) return null;
  if (!exact(value, ["campaign", "slots", "placements"])) {
    throw new ApplicationQueryError("campaign sale detail");
  }
  const campaign = value.campaign;
  if (!exact(campaign, campaignKeys)
    || campaign.id !== campaignId
    || !text(campaign.name, 160)
    || !text(campaign.territory, 160)
    || !text(campaign.status, 40)
    || !text(campaign.product_type, 100)
    || !text(campaign.publication_date, 20)
    || !nonnegativeInteger(campaign.mailing_quantity)
    || !nonnegativeInteger(campaign.configured_slot_count)
    || !nullableMoney(campaign.standard_slot_price_cents)
    || !nullableMoney(campaign.estimated_printing_cost_cents)
    || !nullableMoney(campaign.estimated_postage_cost_cents)
    || typeof campaign.category_exclusivity_enabled !== "boolean"
    || !text(campaign.sales_deadline, 20)
    || !text(campaign.artwork_deadline, 20)
    || !text(campaign.proof_deadline, 20)
    || !text(campaign.print_deadline, 20)
    || !text(campaign.currency, 3)
    || !Array.isArray(value.slots)
    || value.slots.length > 500
    || !Array.isArray(value.placements)
    || value.placements.length > 500) {
    throw new ApplicationQueryError("campaign sale detail");
  }

  const slots = value.slots.map((candidate) => {
    if (!exact(candidate, slotKeys)
      || !isCanonicalUuid(String(candidate.id))
      || !text(candidate.identifier, 100)
      || !text(candidate.side_or_section, 100)
      || !text(candidate.status, 40)
      || !nullableMoney(candidate.standard_price_cents)) {
      throw new ApplicationQueryError("campaign sale detail");
    }
    return candidate as CampaignSlotRecord;
  });
  const slotIds = new Set(slots.map((slot) => slot.id));
  const placements = value.placements.map((candidate) => {
    if (!exact(candidate, placementKeys)
      || !isCanonicalUuid(String(candidate.id))
      || !isCanonicalUuid(String(candidate.campaign_slot_id))
      || !slotIds.has(String(candidate.campaign_slot_id))
      || !nullableMoney(candidate.sale_price_cents)
      || !text(candidate.status, 40)
      || !text(candidate.artwork_status, 40)
      || !text(candidate.advertiser_name, 160)
      || !text(candidate.opportunity_stage, 40)
      || !(candidate.confirmation_state === null
        || confirmationStates.has(String(candidate.confirmation_state)))) {
      throw new ApplicationQueryError("campaign sale detail");
    }
    return {
      id: candidate.id as string,
      campaign_slot_id: candidate.campaign_slot_id as string,
      sale_price_cents: candidate.sale_price_cents as number | null,
      status: candidate.status as string,
      artwork_status: candidate.artwork_status as string,
      advertisers: { name: candidate.advertiser_name as string },
      opportunities: { stage: candidate.opportunity_stage as string },
      confirmation_state: candidate.confirmation_state as CampaignPlacementRecord["confirmation_state"],
    };
  });

  return { campaign: campaign as CampaignDetailRecord, slots, placements };
}

function parseReservationOpportunities(
  value: unknown,
): CampaignReservationOpportunity[] {
  const rows = requireQueryArrayData(
    "campaign reservation opportunities",
    { data: value, error: null },
    1000,
  );
  const seen = new Set<string>();
  return rows.map((row) => {
    if (!exact(row, reservationOpportunityKeys)
      || !reservationOpportunityKey.test(String(row.opportunity_key))
      || seen.has(String(row.opportunity_key))
      || !reservationOpportunityKey.test(String(row.advertiser_key))
      || !text(row.advertiser_name, 160)
      || !eligibleReservationStages.has(String(row.stage))
      || !text(row.assigned_owner_name, 200)
      || !(row.source_campaign_name === null || text(row.source_campaign_name, 160))
      || typeof row.is_renewal !== "boolean"
      || row.is_renewal !== (row.source_campaign_name !== null)) {
      throw new ApplicationQueryError("campaign reservation opportunities");
    }
    const opportunityKey = row.opportunity_key as string;
    seen.add(opportunityKey);
    return {
      opportunityKey,
      advertiserRef: row.advertiser_key as string,
      advertiserName: row.advertiser_name,
      stage: row.stage as string,
      assignedOwnerName: row.assigned_owner_name,
      sourceCampaignName: row.source_campaign_name as string | null,
      isRenewal: row.is_renewal,
    };
  });
}

export async function loadCampaignDetailPageData(
  campaignId: string,
): Promise<CampaignDetailPageData> {
  if (!isCanonicalUuid(campaignId)) notFound();
  const { supabase, organizationId, membership } = await getCurrentContext();
  const [detailResponse, advertisers, opportunityResponse] = await Promise.all([
    (supabase as unknown as RpcClient).rpc("get_campaign_sale_detail", {
      p_org_id: organizationId,
      p_campaign_id: campaignId,
    }),
    loadCampaignAdvertiserOptions(),
    (supabase as unknown as RpcClient).rpc("get_campaign_reservation_opportunities", {
      p_org_id: organizationId,
      p_campaign_id: campaignId,
    }),
  ]);
  const detail = parseCampaignDetail(
    requireQueryData("campaign sale detail", detailResponse),
    campaignId,
  );
  if (!detail) notFound();
  if (!["owner", "administrator", "finance"].includes(membership.role)
    && (detail.campaign.estimated_printing_cost_cents !== null
      || detail.campaign.estimated_postage_cost_cents !== null)) {
    throw new ApplicationQueryError("campaign sale detail");
  }
  const reservationOpportunities = parseReservationOpportunities(
    requireQueryData("campaign reservation opportunities", opportunityResponse),
  );
  const advertiserMap = new Map(advertisers.map((advertiser) => [advertiser.name, advertiser]));
  for (const opportunity of reservationOpportunities) {
    advertiserMap.set(opportunity.advertiserName, {
      id: opportunity.advertiserRef,
      name: opportunity.advertiserName,
    });
  }

  return {
    campaign: detail.campaign,
    slots: detail.slots,
    advertisers: [...advertiserMap.values()],
    placements: detail.placements,
    reservationOpportunities,
    membershipRole: membership.role,
  };
}
