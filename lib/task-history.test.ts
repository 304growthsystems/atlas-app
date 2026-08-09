import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ context: vi.fn(), rpc: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import { loadTaskHistory, TaskHistoryError } from "@/lib/task-history";

const organizationId = "10000000-0000-4000-8000-000000000001";
const membershipId = "20000000-0000-4000-8000-000000000001";
const taskId = "30000000-0000-4000-8000-000000000001";
const occurredAt = "2026-08-08T12:00:00+00:00";

const row = (overrides: Record<string, unknown> = {}) => ({
  event_type: "created",
  actor_display_name: "Atlas Owner",
  occurred_at: occurredAt,
  summary_text: "Task created.",
  field_name: null,
  previous_display_value: null,
  new_display_value: null,
  ...overrides,
});

beforeEach(() => {
  vi.clearAllMocks();
  mocks.context.mockResolvedValue({
    organizationId,
    membership: { id: membershipId, role: "owner" },
    supabase: { rpc: mocks.rpc },
  });
  mocks.rpc.mockResolvedValue({ data: [], error: null });
});

describe("normalized Task history loader", () => {
  it("uses trusted Organization and one exact RPC", async () => {
    mocks.rpc.mockResolvedValue({ data: [row()], error: null });
    await expect(loadTaskHistory(taskId)).resolves.toEqual([{
      eventType: "created",
      actorDisplayName: "Atlas Owner",
      occurredAt: "2026-08-08T12:00:00.000Z",
      summaryText: "Task created.",
      fieldName: null,
      previousDisplayValue: null,
      newDisplayValue: null,
    }]);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith("get_task_history", {
      p_org_id: organizationId,
      p_task_id: taskId,
      p_limit: 100,
    });
  });

  it.each([0, 201, 1.5, Number.NaN])("rejects limit %s", async (limit) => {
    await expect(loadTaskHistory(taskId, limit)).rejects.toBeInstanceOf(TaskHistoryError);
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects malformed Task ID and untrusted roles before RPC", async () => {
    await expect(loadTaskHistory("bad")).rejects.toBeInstanceOf(TaskHistoryError);
    mocks.context.mockResolvedValue({
      organizationId,
      membership: { id: membershipId, role: "advertiser" },
      supabase: { rpc: mocks.rpc },
    });
    await expect(loadTaskHistory(taskId)).rejects.toBeInstanceOf(TaskHistoryError);
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each([
    ["created", "Task created.", null],
    ["started", "Task moved to In Progress.", null],
    ["returned_to_open", "Task returned to Open.", null],
    ["completed", "Task completed.", null],
    ["canceled", "Task canceled.", null],
    ["details_updated", "Task title and description updated.", "details"],
    ["relation_changed", "Task relation changed.", "relation"],
  ])("accepts normalized %s", async (eventType, summaryText, fieldName) => {
    mocks.rpc.mockResolvedValue({ data: [row({ event_type: eventType, summary_text: summaryText, field_name: fieldName })], error: null });
    await expect(loadTaskHistory(taskId)).resolves.toHaveLength(1);
  });

  it.each([
    ["reassigned", "Assigned to Jane Smith.", "assignee", "Unassigned", "Jane Smith"],
    ["due_date_changed", "Task due date updated.", "due_date", "Not set", "2026-08-09 12:00 UTC"],
    ["priority_changed", "Task priority updated.", "priority", "Normal", "High"],
    ["relation_changed", "Task relation changed.", "relation", null, "Campaign: Autumn Atlas"],
  ])("accepts safe %s display values", async (eventType, summaryText, fieldName, previous, next) => {
    mocks.rpc.mockResolvedValue({
      data: [row({ event_type: eventType, summary_text: summaryText, field_name: fieldName, previous_display_value: previous, new_display_value: next })],
      error: null,
    });
    await expect(loadTaskHistory(taskId)).resolves.toHaveLength(1);
  });

  it.each([
    ["extra raw JSON", () => ({ ...row(), previous_values: { title: "secret" } })],
    ["symbol", () => Object.assign(row(), { [Symbol("event_id")]: taskId })],
    ["inherited", () => Object.assign(Object.create({ operation_id: taskId }), row())],
    ["accessor", () => {
      const value = row();
      Object.defineProperty(value, "summary_text", { enumerable: true, get: () => "Task created." });
      return value;
    }],
    ["non-enumerable", () => {
      const value = row();
      Object.defineProperty(value, "summary_text", { enumerable: false, value: "Task created." });
      return value;
    }],
  ])("rejects %s", async (_label, makeRow) => {
    mocks.rpc.mockResolvedValue({ data: [makeRow()], error: null });
    await expect(loadTaskHistory(taskId)).rejects.toBeInstanceOf(TaskHistoryError);
  });

  it.each([
    ["unknown event", { event_type: "deleted" }],
    ["email actor", { actor_display_name: "owner@example.com" }],
    ["UUID summary", { summary_text: taskId }],
    ["ambiguous time", { occurred_at: "2026-08-08T12:00:00" }],
    ["wrong field", { field_name: "priority" }],
    ["raw internal token", { summary_text: "operation_id changed" }],
  ])("rejects %s", async (_label, overrides) => {
    mocks.rpc.mockResolvedValue({ data: [row(overrides)], error: null });
    await expect(loadTaskHistory(taskId)).rejects.toBeInstanceOf(TaskHistoryError);
  });

  it("rejects non-newest-first order", async () => {
    mocks.rpc.mockResolvedValue({
      data: [row({ occurred_at: "2026-08-08T11:00:00+00:00" }), row()],
      error: null,
    });
    await expect(loadTaskHistory(taskId)).rejects.toBeInstanceOf(TaskHistoryError);
  });

  it("accepts null-prototype rows and redacts database failures", async () => {
    mocks.rpc.mockResolvedValue({ data: [Object.assign(Object.create(null), row())], error: null });
    await expect(loadTaskHistory(taskId)).resolves.toHaveLength(1);
    mocks.rpc.mockResolvedValue({ data: null, error: { message: "operation_id SQLSTATE" } });
    const error = await loadTaskHistory(taskId).catch((caught) => caught);
    expect(error).toEqual(new TaskHistoryError());
    expect(String(error)).not.toContain("operation_id");
  });
});
