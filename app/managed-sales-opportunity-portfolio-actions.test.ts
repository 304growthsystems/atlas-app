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

import { enterManagedSalesOpportunityPortfolioItem } from "./managed-sales-opportunity-portfolio-actions";

const itemKey = `msp1_${"a".repeat(64)}`;

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

describe("Managed Opportunity Portfolio entry", () => {
  beforeEach(() => vi.clearAllMocks());

  it("switches context only through the exact opaque command", async () => {
    const rpc = arrange([{ item_key: itemKey, destination_kind: "general_sales_opportunity" }]);
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    await expect(enterManagedSalesOpportunityPortfolioItem({}, formData))
      .rejects.toThrow(`NEXT_REDIRECT:/sales-opportunities/${itemKey}`);
    expect(rpc).toHaveBeenCalledWith("enter_managed_sales_opportunity_portfolio_item", {
      p_item_key: itemKey,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it.each(["", "msp1_bad", `msp1_${"A".repeat(64)}`])(
    "rejects malformed key %s before database access",
    async (value) => {
      const formData = new FormData();
      formData.set("itemKey", value);
      await expect(enterManagedSalesOpportunityPortfolioItem({}, formData)).resolves.toEqual({
        message: "This managed Opportunity is no longer available. Refresh the Portfolio and try again.",
      });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );

  it("redacts stale and malformed command results", async () => {
    arrange(null, { message: `private SQL item=${itemKey}` });
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    const result = await enterManagedSalesOpportunityPortfolioItem({}, formData);
    expect(result.message).not.toContain(itemKey);
    expect(JSON.stringify(result)).not.toMatch(/SQL|organization_id/i);
  });
});
