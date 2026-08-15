import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  relation: vi.fn(),
  history: vi.fn(),
  occurrenceAssignees: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/task-relation-options", () => ({
  TASK_RELATION_TYPES: [
    "campaign", "advertiser", "opportunity", "placement", "artwork_package",
    "payment_receipt", "production_package", "printer_submission", "client",
    "client_service", "service_obligation",
  ],
  loadTaskRelationOptions: mocks.relation,
}));
vi.mock("@/lib/task-history", () => ({ loadTaskHistory: mocks.history }));
vi.mock("@/lib/service-occurrence-task-assignees", () => ({
  loadServiceOccurrenceTaskAssignees: mocks.occurrenceAssignees,
}));

import {
  loadServiceOccurrenceTaskAssigneesAction,
  loadTaskHistoryAction,
  loadTaskRelationOptionsAction,
} from "@/app/task-read-actions";

const taskId = "30000000-0000-4000-8000-000000000001";
const occurrenceId = "40000000-0000-4000-8000-000000000001";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.relation.mockResolvedValue([]);
  mocks.history.mockResolvedValue([]);
  mocks.occurrenceAssignees.mockResolvedValue([]);
});

describe("Task read Server Actions", () => {
  it("accepts exactly relationType and delegates once", async () => {
    await expect(loadTaskRelationOptionsAction({ relationType: "campaign" })).resolves.toEqual({ ok: true, options: [] });
    expect(mocks.relation).toHaveBeenCalledTimes(1);
    expect(mocks.relation).toHaveBeenCalledWith("campaign");
  });

  it("accepts exactly taskId and delegates once", async () => {
    await expect(loadTaskHistoryAction({ taskId })).resolves.toEqual({ ok: true, events: [] });
    expect(mocks.history).toHaveBeenCalledTimes(1);
    expect(mocks.history).toHaveBeenCalledWith(taskId);
  });

  it("loads assignees only through the bounded occurrence loader", async () => {
    await expect(loadServiceOccurrenceTaskAssigneesAction({ occurrenceId }))
      .resolves.toEqual({ ok: true, assignees: [] });
    expect(mocks.occurrenceAssignees).toHaveBeenCalledOnce();
    expect(mocks.occurrenceAssignees).toHaveBeenCalledWith(occurrenceId);
  });

  it.each([
    null,
    { relationType: "campaign", organizationId: taskId },
    { relationType: "website" },
    Object.assign({ relationType: "campaign" }, { [Symbol("role")]: "owner" }),
  ])("rejects malformed relation input without loading", async (input) => {
    await expect(loadTaskRelationOptionsAction(input)).resolves.toEqual({ ok: false, message: "The relation type is invalid." });
    expect(mocks.relation).not.toHaveBeenCalled();
  });

  it.each([
    null,
    { taskId: "bad" },
    { taskId, organizationId: taskId },
    Object.assign({ taskId }, { [Symbol("operationId")]: taskId }),
  ])("rejects malformed history input without loading", async (input) => {
    await expect(loadTaskHistoryAction(input)).resolves.toEqual({ ok: false, message: "Task history could not be loaded." });
    expect(mocks.history).not.toHaveBeenCalled();
  });

  it("returns only redacted failures", async () => {
    mocks.relation.mockRejectedValue(new Error("receipt_id SQLSTATE"));
    mocks.history.mockRejectedValue(new Error("operation_id SQLSTATE"));
    expect(JSON.stringify(await loadTaskRelationOptionsAction({ relationType: "campaign" }))).not.toMatch(/receipt|sqlstate/i);
    expect(JSON.stringify(await loadTaskHistoryAction({ taskId }))).not.toMatch(/operation|sqlstate/i);
  });

  it.each([
    null,
    { occurrenceId: "bad" },
    { occurrenceId, organizationId: occurrenceId },
    Object.assign({ occurrenceId }, { [Symbol("role")]: "owner" }),
  ])("rejects malformed occurrence-assignee input without loading", async (input) => {
    await expect(loadServiceOccurrenceTaskAssigneesAction(input)).resolves.toEqual({
      ok: false,
      message: "Task assignees could not be loaded.",
    });
    expect(mocks.occurrenceAssignees).not.toHaveBeenCalled();
  });
});
