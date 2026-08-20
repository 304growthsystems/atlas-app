import { describe, expect, it } from "vitest";
import { vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  OPERATIONAL_ATTENTION_ACTION_CODES,
  type OperationalAttentionActionCode,
  type OperationalAttentionConditionCode,
} from "@/lib/operational-attention";
import { getOperationalAttentionRoute } from "@/lib/operational-attention-route";

const campaignId = "00000000-0000-4000-8000-000000000111";

function attention(
  actionCode: OperationalAttentionActionCode,
  overrides: Partial<{
    canAct: boolean;
    campaignId: string | null;
    conditionCode: OperationalAttentionConditionCode;
    navigationKey: string;
  }> = {},
) {
  const hasCampaignId = Object.prototype.hasOwnProperty.call(
    overrides,
    "campaignId",
  );
  return {
    actionCode,
    canAct: overrides.canAct ?? true,
    conditionCode: overrides.conditionCode ?? "campaign_release_required",
    navigationKey: overrides.navigationKey ?? `ccn1_${"e".repeat(64)}`,
    subject: {
      type: "campaign",
      id: "00000000-0000-4000-8000-000000000211",
      campaignId: hasCampaignId ? (overrides.campaignId ?? null) : campaignId,
    },
  } as const;
}

describe("operational attention route mapping", () => {
  it.each(OPERATIONAL_ATTENTION_ACTION_CODES)(
    "maps only allowlisted action routes: %s",
    (actionCode) => {
      const route = getOperationalAttentionRoute(attention(actionCode));
      if (actionCode === "system_investigate"
        || actionCode === "renewal_opportunity_create") {
        expect(route).toBeNull();
      } else {
        expect(route).not.toBeNull();
      }
    },
  );

  it("requires campaign id for campaign actions", () => {
    expect(
      getOperationalAttentionRoute(
        attention("campaign_release", { campaignId: null }),
      ),
    ).toBeNull();
  });

  it("blocks arbitrary unknown action code routing", () => {
    expect(
      getOperationalAttentionRoute({
        actionCode: "open_external_url" as OperationalAttentionActionCode,
        canAct: true,
        conditionCode: "campaign_release_required",
        navigationKey: `ccn1_${"e".repeat(64)}`,
        subject: {
          type: "campaign",
          id: "00000000-0000-4000-8000-000000000211",
          campaignId,
        },
      }),
    ).toBeNull();
  });

  it("does not offer direct actions when can_act is false", () => {
    expect(
      getOperationalAttentionRoute(
        attention("financial_resolve", { canAct: false }),
      ),
    ).toBeNull();
  });

  it.each([
    ["campaign_production_review", "production-readiness", "Review"],
    ["campaign_release", "production-release", "View Campaign"],
    ["production_package_create", "production-package", "View Campaign"],
    ["printer_submit", "printer-submission", "View Campaign"],
    ["campaign_record_mailing", "production-closeout", "View Campaign"],
    ["campaign_complete_closeout", "production-closeout", "View Campaign"],
  ] as const)(
    "focuses %s on the authorized campaign page",
    (actionCode, anchor, label) => {
      expect(getOperationalAttentionRoute(attention(actionCode))).toEqual({
        href: `/campaigns/${campaignId}#${anchor}`,
        label,
      });
    },
  );

  it("focuses renewal candidates on the pipeline using only the opaque key", () => {
    expect(getOperationalAttentionRoute(attention("renewal_opportunity_create", {
      conditionCode: "campaign_renewal_candidate",
    }))).toEqual({
      href: `/pipeline?focus=ccn1_${"e".repeat(64)}`,
      label: "Open Pipeline",
    });
    expect(getOperationalAttentionRoute(attention("renewal_opportunity_create", {
      conditionCode: "campaign_renewal_candidate",
      canAct: false,
    }))).toBeNull();
    expect(getOperationalAttentionRoute(attention("renewal_opportunity_create", {
      conditionCode: "campaign_renewal_candidate",
      navigationKey: campaignId,
    }))).toBeNull();
  });

  it.each(["campaign_fill_inventory", "placement_confirm"] as const)(
    "preserves the base campaign destination for %s",
    (actionCode) => {
      expect(getOperationalAttentionRoute(attention(actionCode))).toEqual({
        href: `/campaigns/${campaignId}`,
        label: "View Campaign",
      });
    },
  );

  it("rejects malformed campaign ids before adding a production anchor", () => {
    expect(getOperationalAttentionRoute(attention("campaign_release", {
      campaignId: "not-a-campaign-id",
    }))).toBeNull();
  });

  it("preserves campaign navigation when the actor cannot perform the action", () => {
    expect(getOperationalAttentionRoute(attention("printer_submit", {
      canAct: false,
    }))).toEqual({
      href: `/campaigns/${campaignId}#printer-submission`,
      label: "View Campaign",
    });
  });

  it("focuses financial actions with an opaque reference", () => {
    expect(getOperationalAttentionRoute(attention("financial_receipt_clear")))
      .toEqual({
        href: `/payments?focus=ccn1_${"e".repeat(64)}`,
        label: "Open Payments",
      });
    expect(getOperationalAttentionRoute(attention("financial_receipt_allocate", {
      navigationKey: "not-a-focus-reference",
    }))).toBeNull();
  });

  it("preserves focused Artwork navigation independently of can_act", () => {
    expect(getOperationalAttentionRoute(attention("artwork_review", {
      canAct: false,
    }))).toEqual({
      href: `/artwork?focus=ccn1_${"e".repeat(64)}`,
      label: "Open Artwork",
    });
    expect(getOperationalAttentionRoute(attention("artwork_review", {
      navigationKey: "not-a-focus-reference",
    }))).toBeNull();
  });

  it("routes only actionable timezone configuration attention", () => {
    expect(getOperationalAttentionRoute(attention("system_investigate", {
      conditionCode: "organization_timezone_invalid",
    }))).toEqual({
      href: "/organizations/settings#timezone",
      label: "Manage Timezone",
    });
    expect(getOperationalAttentionRoute(attention("system_investigate", {
      conditionCode: "organization_timezone_invalid",
      canAct: false,
    }))).toBeNull();
    expect(getOperationalAttentionRoute(attention("system_investigate", {
      conditionCode: "organization_timezone_unconfirmed",
    }))).toEqual({
      href: "/organizations/settings#timezone",
      label: "Manage Timezone",
    });
    expect(getOperationalAttentionRoute(attention("system_investigate", {
      conditionCode: "organization_timezone_unconfirmed",
      canAct: false,
    }))).toBeNull();
  });
});
