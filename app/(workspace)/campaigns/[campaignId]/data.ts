import "server-only";

import { notFound } from "next/navigation";

import { getCurrentContext } from "@/lib/auth";
import { requireQueryData } from "@/lib/query";

export type CampaignDetailRecord = {
  id: string;
  name: string;
  territory: string;
  status: string;
  product_type: string;
  publication_date: string;
  mailing_quantity: number;
  configured_slot_count: number;
  standard_slot_price_cents: number;
  estimated_printing_cost_cents: number;
  estimated_postage_cost_cents: number;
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
  standard_price_cents: number;
};

export type CampaignAdvertiserOption = {
  id: string;
  name: string;
};

export type CampaignPlacementRecord = {
  id: string;
  campaign_slot_id: string;
  sale_price_cents: number;
  status: string;
  advertisers: { name: string } | Array<{ name: string }> | null;
  opportunities: { stage: string } | Array<{ stage: string }> | null;
};

export type CampaignDetailPageData = {
  campaign: CampaignDetailRecord;
  slots: CampaignSlotRecord[];
  advertisers: CampaignAdvertiserOption[];
  placements: CampaignPlacementRecord[];
  membershipRole: string;
};

export async function loadCampaignDetailPageData(
  campaignId: string,
): Promise<CampaignDetailPageData> {
  const { supabase, organizationId, membership } = await getCurrentContext();
  const [campaignResponse, slotResponse, advertiserResponse, placementResponse] =
    await Promise.all([
      supabase
        .from("campaigns")
        .select("*")
        .eq("organization_id", organizationId)
        .eq("id", campaignId)
        .maybeSingle(),
      supabase
        .from("campaign_slots")
        .select("*")
        .eq("organization_id", organizationId)
        .eq("campaign_id", campaignId)
        .order("identifier"),
      supabase
        .from("advertisers")
        .select("id,name")
        .eq("organization_id", organizationId)
        .eq("status", "active")
        .order("name"),
      supabase
        .from("placements")
        .select(
          "id,campaign_slot_id,sale_price_cents,status,opportunity_id,advertisers(name),opportunities(stage)",
        )
        .eq("organization_id", organizationId)
        .eq("campaign_id", campaignId)
        .in("status", ["held", "reserved", "confirmed"]),
    ]);

  const campaign = requireQueryData("campaign detail", campaignResponse);
  if (!campaign) notFound();

  return {
    campaign: campaign as CampaignDetailRecord,
    slots: requireQueryData("campaign slots", slotResponse) as CampaignSlotRecord[],
    advertisers: requireQueryData(
      "campaign advertisers",
      advertiserResponse,
    ) as CampaignAdvertiserOption[],
    placements: requireQueryData(
      "campaign placements",
      placementResponse,
    ) as unknown as CampaignPlacementRecord[],
    membershipRole: membership.role,
  };
}