import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "./query";
import {
  executeServiceOccurrenceMaterialization,
  executeServiceOccurrenceResolution,
  loadServiceObligationOccurrences,
  serviceOccurrenceCommandFailure,
} from "./service-obligation-occurrences";

const organizationId = "20000000-0000-4000-8000-000000000001";
const obligationId = "30000000-0000-4000-8000-000000000001";
const occurrenceId = "40000000-0000-4000-8000-000000000001";
const taskId = "41000000-0000-4000-8000-000000000001";
const membershipId = "50000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-02T12:00:00.000Z";

const row = (overrides: Record<string, unknown> = {}) => ({
  service_obligation_occurrence_id: occurrenceId,
  obligation_code: "monthly_site_review",
  obligation_title: "Monthly Site Review",
  scheduled_on: "2028-01-01",
  status: "open",
  is_overdue: true,
  satisfied_at: null,
  waived_at: null,
  resolution_summary: null,
  created_at: timestamp,
  can_satisfy: true,
  can_waive: true,
  has_active_task_handoff: false,
  active_handoff_task_id: null,
  active_handoff_task_status: null,
  active_handoff_task_title: null,
  active_handoff_assignee_display_name: null,
  ...overrides,
});

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: membershipId, role: "owner", status: "active" },
  } as never);
  return rpc;
}

describe("Service Obligation Occurrence server-only loader", () => {
  beforeEach(() => vi.clearAllMocks());

  it("uses one read RPC with trusted Organization context", async () => {
    const rpc = context([row()]);
    await expect(loadServiceObligationOccurrences(obligationId)).resolves
      .toEqual([{
        serviceObligationOccurrenceId: occurrenceId,
        obligationCode: "monthly_site_review",
        obligationTitle: "Monthly Site Review",
        scheduledOn: "2028-01-01",
        status: "open",
        isOverdue: true,
        satisfiedAt: null,
        waivedAt: null,
        resolutionSummary: null,
        createdAt: timestamp,
        canSatisfy: true,
        canWaive: true,
        hasActiveTaskHandoff: false,
        activeHandoffTaskId: null,
        activeHandoffTaskStatus: null,
        activeHandoffTaskTitle: null,
        activeHandoffAssigneeDisplayName: null,
      }]);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(
      "get_service_obligation_occurrences",
      {
        p_org_id: organizationId,
        p_service_obligation_id: obligationId,
        p_scope: "open",
        p_limit: 100,
      },
    );
  });

  it.each(["open", "satisfied", "waived", "all"] as const)(
    "accepts the closed %s scope",
    async (scope) => {
      const rpc = context([]);
      await loadServiceObligationOccurrences(obligationId, scope, 17);
      expect(rpc).toHaveBeenCalledWith(
        "get_service_obligation_occurrences",
        expect.objectContaining({ p_scope: scope, p_limit: 17 }),
      );
    },
  );

  it.each([
    ["BAD", "open", 100],
    [obligationId, "current", 100],
    [obligationId, "all", 0],
    [obligationId, "all", 201],
    [obligationId, "all", 1.5],
  ])("rejects invalid loader input before context %#", async (id, scope, limit) => {
    await expect(loadServiceObligationOccurrences(
      id as string, scope as never, limit as number,
    )).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it.each([
    { organization_id: organizationId },
    { service_obligation_occurrence_id: "BAD" },
    { obligation_code: "Bad Code" },
    { obligation_title: "<unsafe>" },
    { scheduled_on: "tomorrow" },
    { status: "failed" },
    { is_overdue: "yes" },
    { created_at: "yesterday" },
    { can_satisfy: true, can_waive: false },
    { has_active_task_handoff: "yes" },
    { has_active_task_handoff: false, active_handoff_task_id: taskId },
    { has_active_task_handoff: true },
    { has_active_task_handoff: true, active_handoff_task_id: taskId,
      active_handoff_task_status: "completed",
      active_handoff_task_title: "Follow up" },
    { has_active_task_handoff: true, active_handoff_task_id: taskId,
      active_handoff_task_status: "open",
      active_handoff_task_title: "Follow up",
      active_handoff_assignee_display_name: membershipId },
    { status: "open", resolution_summary: "hidden" },
    { status: "satisfied", satisfied_at: null, is_overdue: false,
      can_satisfy: false, can_waive: false },
  ])("rejects malformed or expanded rows %#", async (override) => {
    context([row(override)]);
    await expect(loadServiceObligationOccurrences(obligationId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("accepts terminal rows and Salesperson summary coarsening", async () => {
    context([row({
      status: "satisfied", is_overdue: false, satisfied_at: timestamp,
      resolution_summary: null, can_satisfy: false, can_waive: false,
    })]);
    await expect(loadServiceObligationOccurrences(obligationId, "satisfied"))
      .resolves.toHaveLength(1);
  });

  it("accepts one bounded active Task handoff without a broad Task row", async () => {
    context([row({
      has_active_task_handoff: true,
      active_handoff_task_id: taskId,
      active_handoff_task_status: "in_progress",
      active_handoff_task_title: "Coordinate the service review",
      active_handoff_assignee_display_name: "Avery Administrator",
    })]);
    await expect(loadServiceObligationOccurrences(obligationId)).resolves
      .toEqual([expect.objectContaining({
        hasActiveTaskHandoff: true,
        activeHandoffTaskId: taskId,
        activeHandoffTaskStatus: "in_progress",
        activeHandoffTaskTitle: "Coordinate the service review",
        activeHandoffAssigneeDisplayName: "Avery Administrator",
      })]);
  });

  it("rejects rows outside authoritative ordering", async () => {
    context([
      row({ service_obligation_occurrence_id:
        "40000000-0000-4000-8000-000000000002", scheduled_on: "2028-01-02",
      }),
      row(),
    ]);
    await expect(loadServiceObligationOccurrences(obligationId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

describe("Service Occurrence command DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("materializes through exactly one RPC and validates exact result", async () => {
    const rpc = context([{
      created_occurrence_ids: [occurrenceId], created_count: 1,
      has_more: true, replayed: false,
    }]);
    await expect(executeServiceOccurrenceMaterialization({
      p_operation_id: membershipId,
      p_service_obligation_id: obligationId,
      p_limit: 1,
    }, 1)).resolves.toEqual({
      createdOccurrenceIds: [occurrenceId], createdCount: 1,
      hasMore: true, replayed: false,
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(
      "materialize_service_obligation_occurrences",
      expect.objectContaining({ p_org_id: organizationId }),
    );
  });

  it.each([
    [],
    [{ created_occurrence_ids: [], created_count: 1,
      has_more: false, replayed: false }],
    [{ created_occurrence_ids: [occurrenceId, occurrenceId], created_count: 2,
      has_more: false, replayed: false }],
    [{ created_occurrence_ids: ["BAD"], created_count: 1,
      has_more: false, replayed: false }],
    [{ created_occurrence_ids: [], created_count: 0,
      has_more: false, replayed: false, operation_id: membershipId }],
  ] as unknown[])('rejects malformed materialization result %#', async (data) => {
    context(data);
    await expect(executeServiceOccurrenceMaterialization({}, 1))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("resolves through one RPC with strict terminal timestamps", async () => {
    const rpc = context([{
      service_obligation_occurrence_id: occurrenceId,
      status: "waived", satisfied_at: null, waived_at: timestamp,
      resolution_summary: "Intentionally excused.", replayed: true,
    }]);
    await expect(executeServiceOccurrenceResolution(
      "waive_service_obligation_occurrence",
      { p_occurrence_id: occurrenceId },
    )).resolves.toMatchObject({ status: "waived", replayed: true });
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it.each([
    "NOT_AUTHORIZED",
    "SERVICE_OCCURRENCE_NOT_FOUND",
    "SERVICE_OCCURRENCE_INVALID_INPUT",
    "SERVICE_OCCURRENCE_INVALID_STATE",
    "SERVICE_OCCURRENCE_OPERATION_CONFLICT",
    "ORGANIZATION_TIMEZONE_INVALID",
  ] as const)("maps only stable %s tokens", (token) => {
    expect(serviceOccurrenceCommandFailure({ message: `${token}: private` }))
      .toBe(token);
  });

  it("redacts unknown database errors", () => {
    expect(serviceOccurrenceCommandFailure({
      message: "service_occurrence_operations_secret_constraint",
    })).toBe("SERVICE_OCCURRENCE_COMMAND_FAILED");
  });
});
