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

import { enterManagedLeadPortfolioItem } from "./managed-lead-portfolio-actions";

const itemKey = `msp1_${"a".repeat(64)}`;

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

describe("Managed Lead Portfolio entry", () => {
  beforeEach(() => { vi.clearAllMocks(); });

  it("switches context only through the exact opaque lead command", async () => {
    const rpc = arrange([{ item_key: itemKey, destination_kind: "managed_lead" }]);
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    await expect(enterManagedLeadPortfolioItem({}, formData))
      .rejects.toThrow(`NEXT_REDIRECT:/managed-leads/${itemKey}`);
    expect(rpc).toHaveBeenCalledWith("enter_managed_lead_portfolio_item", {
      p_item_key: itemKey,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it.each(["", "msp1_bad", `msp1_${"A".repeat(64)}`])(
    "rejects malformed key %s before database access",
    async (value) => {
      const formData = new FormData();
      formData.set("itemKey", value);
      await expect(enterManagedLeadPortfolioItem({}, formData)).resolves.toEqual({
        message: "This managed lead is no longer available. Refresh the Portfolio and try again.",
      });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );

  it.each([
    [null, { message: `private SQL item=${itemKey}` }],
    [[{ item_key: itemKey, destination_kind: "managed_service_work" }], null],
    [[{ item_key: itemKey, destination_kind: "managed_lead", organization_id: "private" }], null],
  ])("coarsens stale and malformed command results", async (data, error) => {
    arrange(data, error);
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    const result = await enterManagedLeadPortfolioItem({}, formData);
    expect(result.message).toBe(
      "This managed lead is no longer available. Refresh the Portfolio and try again.",
    );
    expect(JSON.stringify(result)).not.toContain(itemKey);
  });
});
