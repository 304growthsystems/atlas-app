import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ execute: vi.fn(), revalidate: vi.fn() }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidate }));
vi.mock("@/lib/client-service-reports", () => ({
  ClientServiceReportCommandError: class ClientServiceReportCommandError extends Error {
    constructor(readonly code: string) { super(code); }
  },
  executeFinalizeReport: mocks.execute,
}));
import { finalizeClientServiceReportAction } from "./client-service-report-actions";

const input = { clientServiceKey: `msp1_${"a".repeat(64)}`, windowStart: "2026-07-01",
  windowEnd: "2026-07-31", operatorSummary: "Delivery remained on schedule.",
  operatorPriorities: "Complete the next scheduled review.", expectedRevision: 0,
  operationId: "10000000-0000-4000-8000-000000000001" };

describe("finalizeClientServiceReportAction", () => {
  beforeEach(() => { mocks.execute.mockReset(); mocks.revalidate.mockReset(); });
  it("normalizes operator text and returns exact replay state", async () => {
    mocks.execute.mockResolvedValue({ revision: 1, replayed: true });
    expect(await finalizeClientServiceReportAction({ ...input, operatorSummary: "  Delivery remained on schedule.  " }))
      .toEqual({ ok: true, revision: 1, replayed: true });
    expect(mocks.execute).toHaveBeenCalledWith({ ...input, operatorSummary: "Delivery remained on schedule." });
  });
  it.each(["", "password=hidden", "x\u200By", "<script>"])("rejects unsafe summary %j", async (operatorSummary) => {
    expect(await finalizeClientServiceReportAction({ ...input, operatorSummary })).toEqual({ ok: false, code: "INVALID_INPUT" });
    expect(mocks.execute).not.toHaveBeenCalled();
  });
  it("rejects extra browser authority", async () => {
    expect(await finalizeClientServiceReportAction({ ...input, organizationId: "attacker" })).toEqual({ ok: false, code: "INVALID_INPUT" });
  });
});
