import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  redirect: vi.fn((path: string) => { throw new Error(`NEXT_REDIRECT:${path}`); }),
  revalidatePath: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import { enterProviderWonSaleOnboardingPortfolioItem } from "./won-sale-onboarding-portfolio-actions";

const itemKey = `msp1_${"a".repeat(64)}`;

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

describe("provider Won-Sale onboarding Portfolio entry", () => {
  beforeEach(() => vi.clearAllMocks());

  it("enters Client context and redirects only to the returned opaque destination", async () => {
    const rpc = arrange([{
      item_key: itemKey,
      destination_kind: "general_sales_opportunity",
    }]);
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    await expect(enterProviderWonSaleOnboardingPortfolioItem({}, formData))
      .rejects.toThrow(`NEXT_REDIRECT:/sales-opportunities/${itemKey}`);
    expect(rpc).toHaveBeenCalledWith(
      "enter_provider_won_sale_onboarding_portfolio_item",
      { p_item_key: itemKey },
    );
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it.each(["", "msp1_bad", `msp1_${"A".repeat(64)}`])(
    "rejects malformed item key %s before database access",
    async (value) => {
      const formData = new FormData();
      formData.set("itemKey", value);
      await expect(enterProviderWonSaleOnboardingPortfolioItem({}, formData))
        .resolves.toEqual({
          message: "This won-sale onboarding item is no longer available. Refresh the Portfolio and try again.",
        });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );

  it.each([
    [null, { message: `private SQL item=${itemKey}` }],
    [[{ item_key: itemKey }], null],
    [[{
      item_key: `msp1_${"b".repeat(64)}`,
      destination_kind: "general_sales_opportunity",
    }], null],
  ])("redacts stale, failed, and malformed command results %#", async (data, error) => {
    arrange(data, error);
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    const result = await enterProviderWonSaleOnboardingPortfolioItem({}, formData);
    expect(result).toEqual({
      message: "This won-sale onboarding item is no longer available. Refresh the Portfolio and try again.",
    });
    expect(JSON.stringify(result)).not.toMatch(/SQL|organization_id|msp1_/i);
  });
});
