import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn(), rpc: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import { loadFinalizedReport, loadReportPreview } from "./client-service-reports";
import { ApplicationQueryError } from "./query";

const organizationId = "10000000-0000-4000-8000-000000000001";
const snapshotKey = `msp1_${"a".repeat(64)}`;
const salesEvidence = {
  sales_source_applicable: true,
  sales_source_complete: true,
  lead_received_count: 4,
  first_contact_completed_count: 3,
  awaiting_first_contact_count: 1,
  overdue_first_contact_count: 1,
  follow_up_completed_count: 2,
  overdue_follow_up_count: 1,
  lead_qualified_count: 2,
  lead_disqualified_count: 1,
  lead_converted_count: 1,
  opportunity_created_count: 4,
  opportunity_open_count: 2,
  opportunity_won_count: 1,
  opportunity_lost_count: 1,
  opportunity_overdue_next_action_count: 1,
  opportunity_stage_distribution: {
    new: 1, qualified: 1, proposal: 0, decision: 0, won: 1, lost: 1,
  },
};
const onboardingEvidence = {
  onboarding_source_applicable: true,
  onboarding_source_complete: true,
  onboarding_decision_required_count: 1,
  no_onboarding_decision_count: 0,
  sold_service_confirmed_count: 2,
  service_handoff_pending_count: 1,
  service_handoff_completed_count: 1,
  existing_service_linked_count: 0,
};
const hiddenCoreEvidence = {
  playbook_version: null,
  playbook_applied_on: null,
  request_lineage_available: null,
  expected_occurrence_count: null,
  satisfied_occurrence_count: null,
  waived_occurrence_count: null,
  open_occurrence_count: null,
  overdue_occurrence_count: null,
  on_time_satisfied_count: null,
  standard_request_count: null,
  requested_request_count: null,
  received_request_count: null,
  resolved_request_count: null,
  canceled_request_count: null,
};
const hiddenPreviewCoreEvidence = {
  ...hiddenCoreEvidence,
  materialized_occurrence_count: null,
  missing_occurrence_count: null,
  unexpected_occurrence_count: null,
};
const hiddenOnboardingEvidence = {
  onboarding_source_applicable: false,
  onboarding_source_complete: true,
  onboarding_decision_required_count: null,
  no_onboarding_decision_count: null,
  sold_service_confirmed_count: null,
  service_handoff_pending_count: null,
  service_handoff_completed_count: null,
  existing_service_linked_count: null,
};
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
  ...salesEvidence,
  ...onboardingEvidence,
};

const basePreviewRow = {
  client_service_key: baseRow.client_service_key,
  current_report_revision: 2,
  client_name: baseRow.client_name,
  service_code: baseRow.service_code,
  service_name: baseRow.service_name,
  service_status: baseRow.service_status,
  organization_timezone: baseRow.organization_timezone,
  local_today: "2028-09-01",
  playbook_version: baseRow.playbook_version,
  playbook_applied_on: baseRow.playbook_applied_on,
  request_lineage_available: true,
  expected_occurrence_count: 4,
  materialized_occurrence_count: 4,
  missing_occurrence_count: 0,
  unexpected_occurrence_count: 0,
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
  evaluated_source_count: 8,
  is_truncated: false,
  evaluation_complete: true,
  ...salesEvidence,
  ...onboardingEvidence,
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

  it("rejects accessor and non-plain payloads without invoking getters", async () => {
    const getter = vi.fn(() => "Acme Dental");
    const accessorRow = { ...baseRow };
    Object.defineProperty(accessorRow, "client_name", { enumerable: true, get: getter });
    mocks.rpc.mockResolvedValueOnce({ data: [accessorRow], error: null });
    await expect(loadFinalizedReport(snapshotKey)).rejects
      .toBeInstanceOf(ApplicationQueryError);
    expect(getter).not.toHaveBeenCalled();

    const inheritedRow = Object.assign(Object.create({ inherited: true }), baseRow);
    mocks.rpc.mockResolvedValueOnce({ data: [inheritedRow], error: null });
    await expect(loadFinalizedReport(snapshotKey)).rejects
      .toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    { ...baseRow, opportunity_stage_distribution: {
      ...salesEvidence.opportunity_stage_distribution, extra: 0,
    } },
    { ...baseRow, opportunity_stage_distribution: {
      ...salesEvidence.opportunity_stage_distribution, won: 2,
    } },
    { ...baseRow, service_handoff_pending_count: 2 },
    { ...baseRow, first_contact_completed_count: 4 },
  ])("rejects malformed or inconsistent evidence %#", async (row) => {
    mocks.rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadFinalizedReport(snapshotKey)).rejects
      .toBeInstanceOf(ApplicationQueryError);
  });

  it("accepts the exact stage object and returns safe aggregate evidence", async () => {
    await expect(loadFinalizedReport(snapshotKey)).resolves.toMatchObject({
      salesEvidence: {
        leadReceivedCount: 4,
        opportunityStageDistribution: salesEvidence.opportunity_stage_distribution,
      },
      onboardingEvidence: {
        soldServiceConfirmedCount: 2,
        serviceHandoffCompletedCount: 1,
      },
    });
  });

  it("accepts an immutable finalized projection with all core delivery evidence redacted", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      ...baseRow,
      ...hiddenCoreEvidence,
      ...hiddenOnboardingEvidence,
    }], error: null });
    await expect(loadFinalizedReport(snapshotKey)).resolves.toMatchObject({
      evaluationComplete: true,
      expectedCount: null,
      satisfiedCount: null,
      openCount: null,
      standardRequestCount: null,
      onboardingEvidence: { applicable: false, complete: true },
    });
  });

  it.each([
    { ...baseRow, expected_occurrence_count: 5 },
    { ...baseRow, overdue_occurrence_count: 2 },
    { ...baseRow, on_time_satisfied_count: 4 },
    { ...baseRow, standard_request_count: 3 },
    { ...baseRow, playbook_version: null },
  ])("rejects inconsistent finalized core evidence %#", async (row) => {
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

describe("report preview evidence", () => {
  const previewKey = basePreviewRow.client_service_key;

  beforeEach(() => {
    mocks.rpc.mockResolvedValue({ data: [basePreviewRow], error: null });
  });

  it("returns complete Sales and onboarding evidence from an exact row", async () => {
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .resolves.toMatchObject({
        evaluationComplete: true,
        salesEvidence: { applicable: true, complete: true, opportunityWonCount: 1 },
        onboardingEvidence: { applicable: true, complete: true, existingServiceLinkedCount: 0 },
      });
  });

  it("represents missing Sales as non-applicable nulls rather than false zeros", async () => {
    const missingSales = Object.fromEntries(
      Object.keys(salesEvidence).filter((key) => !key.startsWith("sales_source_"))
        .map((key) => [key, null]),
    );
    mocks.rpc.mockResolvedValue({ data: [{
      ...basePreviewRow,
      sales_source_applicable: false,
      sales_source_complete: true,
      ...missingSales,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .resolves.toMatchObject({
        evaluationComplete: true,
        salesEvidence: {
          applicable: false,
          complete: true,
          leadReceivedCount: null,
          opportunityStageDistribution: null,
        },
      });

    mocks.rpc.mockResolvedValue({ data: [{
      ...basePreviewRow,
      sales_source_applicable: false,
      sales_source_complete: true,
      ...missingSales,
      lead_received_count: 0,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("returns missing Service Delivery as incomplete onboarding and an incomplete preview", async () => {
    const missingOnboarding = Object.fromEntries(
      Object.keys(onboardingEvidence).filter((key) => !key.startsWith("onboarding_source_"))
        .map((key) => [key, null]),
    );
    const row = {
      ...basePreviewRow,
      ...hiddenPreviewCoreEvidence,
      priority_code: "incomplete",
      summary_text: "Service onboarding evidence is incomplete.",
      evaluation_complete: false,
      onboarding_source_applicable: true,
      onboarding_source_complete: false,
      ...missingOnboarding,
    };
    mocks.rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .resolves.toMatchObject({
        priority: "incomplete",
        evaluationComplete: false,
        expectedCount: null,
        satisfiedCount: null,
        standardRequestCount: null,
        onboardingEvidence: {
          applicable: true,
          complete: false,
          soldServiceConfirmedCount: null,
        },
      });

    mocks.rpc.mockResolvedValue({ data: [{
      ...row, priority_code: "attention", evaluation_complete: true,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .rejects.toBeInstanceOf(ApplicationQueryError);

    mocks.rpc.mockResolvedValue({ data: [{
      ...row, expected_occurrence_count: 0,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    { ...basePreviewRow, materialized_occurrence_count: 3 },
    { ...basePreviewRow, expected_occurrence_count: 5 },
    { ...basePreviewRow, overdue_occurrence_count: 2 },
    { ...basePreviewRow, on_time_satisfied_count: 4 },
    { ...basePreviewRow, standard_request_count: 3 },
    { ...basePreviewRow, request_lineage_available: false },
  ])("rejects inconsistent preview core evidence %#", async (row) => {
    mocks.rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("accepts visible occurrence evidence without Playbook Request lineage", async () => {
    mocks.rpc.mockResolvedValue({ data: [{
      ...basePreviewRow,
      playbook_version: null,
      playbook_applied_on: null,
      request_lineage_available: false,
      standard_request_count: null,
      requested_request_count: null,
      received_request_count: null,
      resolved_request_count: null,
      canceled_request_count: null,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .resolves.toMatchObject({ expectedCount: 4, standardRequestCount: null });
  });

  it("rejects nested accessor and prototype stage payloads", async () => {
    const getter = vi.fn(() => 1);
    const accessorStages = { ...salesEvidence.opportunity_stage_distribution };
    Object.defineProperty(accessorStages, "new", { enumerable: true, get: getter });
    mocks.rpc.mockResolvedValueOnce({ data: [{
      ...basePreviewRow, opportunity_stage_distribution: accessorStages,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getter).not.toHaveBeenCalled();

    const inheritedStages = Object.assign(
      Object.create({ internal: 1 }),
      salesEvidence.opportunity_stage_distribution,
    );
    mocks.rpc.mockResolvedValueOnce({ data: [{
      ...basePreviewRow, opportunity_stage_distribution: inheritedStages,
    }], error: null });
    await expect(loadReportPreview(previewKey, "2028-08-01", "2028-08-31"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});
