import type {
  OperationalAttention,
  OperationalAttentionActionCode,
} from "@/lib/operational-attention";

export const CAMPAIGN_ACTION_CODES = [
  "campaign_fill_inventory",
  "placement_confirm",
  "campaign_production_review",
  "campaign_release",
  "production_package_create",
  "printer_submit",
  "campaign_record_mailing",
  "campaign_complete_closeout",
] as const satisfies readonly OperationalAttentionActionCode[];

export const ARTWORK_ACTION_CODES = [
  "artwork_request",
  "artwork_version_record",
  "artwork_review",
  "artwork_release_for_print",
] as const satisfies readonly OperationalAttentionActionCode[];

export const FINANCIAL_ACTION_CODES = [
  "financial_requirement_create",
  "financial_receipt_clear",
  "financial_receipt_allocate",
  "financial_resolve",
] as const satisfies readonly OperationalAttentionActionCode[];

export type OperationalAttentionRoute = {
  href: string;
  label: "Review" | "View Campaign" | "Open Artwork" | "Open Payments" | "Open Pipeline" | "Manage Timezone";
};

const CAMPAIGN_CODE_SET = new Set<string>(CAMPAIGN_ACTION_CODES);
const ARTWORK_CODE_SET = new Set<string>(ARTWORK_ACTION_CODES);
const FINANCIAL_CODE_SET = new Set<string>(FINANCIAL_ACTION_CODES);
const CAMPAIGN_ACTION_ANCHORS: Partial<Record<OperationalAttentionActionCode, string>> = {
  campaign_production_review: "production-readiness",
  campaign_release: "production-release",
  production_package_create: "production-package",
  printer_submit: "printer-submission",
  campaign_record_mailing: "production-closeout",
  campaign_complete_closeout: "production-closeout",
};
const CANONICAL_UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export function getOperationalAttentionRoute(
  attention: Pick<
    OperationalAttention,
    "actionCode" | "canAct" | "conditionCode" | "subject" | "navigationKey"
  >,
): OperationalAttentionRoute | null {
  if ((attention.conditionCode === "organization_timezone_invalid"
    || attention.conditionCode === "organization_timezone_unconfirmed")
    && attention.actionCode === "system_investigate"
    && attention.canAct) {
    return {
      href: "/organizations/settings#timezone",
      label: "Manage Timezone",
    };
  }

  if (attention.conditionCode === "campaign_renewal_candidate"
    && attention.actionCode === "renewal_opportunity_create") {
    if (!attention.canAct || !/^ccn1_[0-9a-f]{64}$/.test(attention.navigationKey)) {
      return null;
    }
    return {
      href: `/pipeline?focus=${attention.navigationKey}`,
      label: "Open Pipeline",
    };
  }

  if (CAMPAIGN_CODE_SET.has(attention.actionCode)) {
    const campaignId = attention.subject.campaignId;
    if (!campaignId || !CANONICAL_UUID.test(campaignId)) return null;
    const anchor = CAMPAIGN_ACTION_ANCHORS[attention.actionCode];

    return {
      href: `/campaigns/${campaignId}${anchor ? `#${anchor}` : ""}`,
      label: attention.actionCode === "campaign_production_review"
        ? "Review"
        : "View Campaign",
    };
  }

  if (ARTWORK_CODE_SET.has(attention.actionCode)) {
    if (!/^ccn1_[0-9a-f]{64}$/.test(attention.navigationKey)) return null;
    return {
      href: `/artwork?focus=${attention.navigationKey}`,
      label: "Open Artwork",
    };
  }

  if (FINANCIAL_CODE_SET.has(attention.actionCode)) {
    if (!attention.canAct) return null;
    if (!/^ccn1_[0-9a-f]{64}$/.test(attention.navigationKey)) return null;
    return {
      href: `/payments?focus=${attention.navigationKey}`,
      label: "Open Payments",
    };
  }

  return null;
}
