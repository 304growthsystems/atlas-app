import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn(), rpc: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import { loadFinalizedReport } from "./client-service-reports";
import { ApplicationQueryError } from "./query";

const organizationId = "10000000-0000-4000-8000-000000000001";
const snapshotKey = `msp1_${"a".repeat(64)}`;
const baseRow = {
  report_key: `msp1_${"b".repeat(64)}`,
  report_snapshot_key: snapshotKey,
  supersedes_snapshot_key: null,
  client_service_key: `msp1_${"c".repeat(64)}`,
  report_revision: 2,
  is_current: true,
  window_start: "2028-08-01",
  window_end: "2028-08-31",
  organization_timezone: "America/New_York",
  client_name: "Acme Dental",
  service_code: "website_care",
  service_name: "Website Care",
  service_status: "active",
  playbook_version: 1,
  playbook_applied_on: "2028-07-01",
  request_lineage_available: true,
  expected_occurrence_count: 4,
  satisfied_occurrence_count: 3,
  waived_occurrence_count: 0,
  open_occurrence_count: 1,
  overdue_occurrence_count: 0,
  on_time_satisfied_count: 3,
  standard_request_count: 2,
  requested_request_count: 1,
  received_request_count: 0,
  resolved_request_count: 1,
  canceled_request_count: 0,
  priority_code: "attention",
  summary_text: "One supported item remains open.",
  operator_summary_text: "Delivery remains on plan.",
  operator_priorities_text: "Complete the open review.",
  finalized_at: "2028-09-01T14:00:00.000Z",
  evaluated_report_count: 1,
  is_truncated: false,
  evaluation_complete: true,
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({
    organizationId,
    supabase: { rpc: mocks.rpc },
  });
  mocks.rpc.mockResolvedValue({ data: [baseRow], error: null });
});

describe("finalized report focus", () => {
  it("strictly parses one exact actor-bound snapshot", async () => {
    await expect(loadFinalizedReport(snapshotKey)).resolves.toMatchObject({
      snapshotKey,
      revision: 2,
      clientName: "Acme Dental",
      operatorSummary: "Delivery remains on plan.",
    });
    expect(mocks.rpc).toHaveBeenCalledWith(
      "get_finalized_client_service_report_focus",
      { p_org_id: organizationId, p_snapshot_key: snapshotKey },
    );
  });

  it("returns no record for a stale or foreign opaque destination", async () => {
    mocks.rpc.mockResolvedValue({ data: [], error: null });
    await expect(loadFinalizedReport(snapshotKey)).resolves.toBeNull();
  });

  it.each([
    { ...baseRow, report_snapshot_key: `msp1_${"d".repeat(64)}` },
    { ...baseRow, extra_internal_id: organizationId },
    { ...baseRow, request_lineage_available: false },
    { ...baseRow, evaluated_report_count: 2 },
  ])("fails closed for malformed focused payload %#", async (row) => {
    mocks.rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadFinalizedReport(snapshotKey)).rejects
      .toBeInstanceOf(ApplicationQueryError);
  });

  it("rejects malformed keys before context lookup and redacts database failures", async () => {
    await expect(loadFinalizedReport("msp1_bad")).rejects
      .toBeInstanceOf(ApplicationQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();

    mocks.rpc.mockResolvedValue({ data: null, error: {
      message: `SQLSTATE private ${organizationId}`,
    } });
    const error = await loadFinalizedReport(snapshotKey).catch((value) => value);
    expect(error).toBeInstanceOf(ApplicationQueryError);
    expect(String(error)).not.toContain(organizationId);
    expect(String(error)).not.toContain("SQLSTATE");
  });
});
