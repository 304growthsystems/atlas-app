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

import {
  enterManagedPortfolioItem,
  resolveManagedPortfolioOccurrence,
} from "./managed-portfolio-actions";

const itemKey = `msp1_${"a".repeat(64)}`;
const operationId = "70000000-0000-4000-8000-000000000001";

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

describe("managed Portfolio actions", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.spyOn(console, "error").mockImplementation(() => undefined);
  });

  it("enters only through an item-bound authoritative command", async () => {
    const rpc = arrange([{ item_key: itemKey, destination_kind: "managed_service_work" }]);
    const formData = new FormData();
    formData.set("itemKey", itemKey);
    await expect(enterManagedPortfolioItem({}, formData))
      .rejects.toThrow(`NEXT_REDIRECT:/managed-work/${itemKey}`);
    expect(rpc).toHaveBeenCalledWith("enter_managed_client_portfolio_item", { p_item_key: itemKey });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it.each(["", "msp1_bad", operationId, `msp1_${"A".repeat(64)}`])(
    "rejects malformed entry %s without an RPC",
    async (value) => {
      const formData = new FormData();
      formData.set("itemKey", value);
      await expect(enterManagedPortfolioItem({}, formData)).resolves.toEqual({
        message: "This managed work item is no longer available. Refresh the Portfolio and try again.",
      });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );

  it("resolves through the opaque wrapper with normalized nonblank evidence", async () => {
    const rpc = arrange([{ status: "satisfied", scheduled_on: "2026-08-20", replayed: false }]);
    const formData = new FormData();
    formData.set("summary", "  Reviewed and completed.  ");
    await expect(resolveManagedPortfolioOccurrence(
      itemKey, operationId, "satisfy", {}, formData,
    )).resolves.toEqual({ success: true, message: "Service work completed." });
    expect(rpc).toHaveBeenCalledWith("resolve_managed_client_portfolio_occurrence", {
      p_item_key: itemKey,
      p_operation_id: operationId,
      p_summary: "Reviewed and completed.",
      p_resolution: "satisfy",
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/managed-portfolio");
  });

  it("preserves exact replay calls and safe changed-replay redaction", async () => {
    const rpc = arrange([{ status: "satisfied", scheduled_on: "2026-08-20", replayed: true }]);
    const formData = new FormData();
    formData.set("summary", "Reviewed and completed.");
    const invoke = () => resolveManagedPortfolioOccurrence(
      itemKey, operationId, "satisfy", {}, formData,
    );
    await expect(Promise.all([invoke(), invoke()])).resolves.toHaveLength(2);
    expect(rpc.mock.calls[0]).toEqual(rpc.mock.calls[1]);

    arrange(null, { code: "P0001", message: `operation_id=${operationId} item=${itemKey}` });
    const failed = await invoke();
    expect(failed.message).toBe("This managed work item is no longer available. Refresh the Portfolio and try again.");
    expect(JSON.stringify({ failed, logs: vi.mocked(console.error).mock.calls }))
      .not.toContain(operationId);
  });

  it.each(["", "   ", "<script>", "x".repeat(1001)])(
    "keeps resolution notes required and bounded",
    async (summary) => {
      const formData = new FormData();
      formData.set("summary", summary);
      await expect(resolveManagedPortfolioOccurrence(
        itemKey, operationId, "waive", {}, formData,
      )).resolves.toEqual({ message: "Review the resolution note and try again." });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );
});
