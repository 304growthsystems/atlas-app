import { describe, expect, it } from "vitest";
import { vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  OPERATIONAL_ATTENTION_ACTION_CODES,
  type OperationalAttentionActionCode,
} from "@/lib/operational-attention";
import { getOperationalAttentionRoute } from "@/lib/operational-attention-route";

const campaignId = "00000000-0000-4000-8000-000000000111";

function attention(
  actionCode: OperationalAttentionActionCode,
  overrides: Partial<{
    canAct: boolean;
    campaignId: string | null;
  }> = {},
) {
  const hasCampaignId = Object.prototype.hasOwnProperty.call(
    overrides,
    "campaignId",
  );
  return {
    actionCode,
    canAct: overrides.canAct ?? true,
    navigationKey: `ccn1_${"e".repeat(64)}`,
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
      if (actionCode === "system_investigate") {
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
});
