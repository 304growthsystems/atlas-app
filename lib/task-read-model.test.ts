import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  rpc: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  loadTaskAssignableMembers,
  loadTaskAssignableMembersForCreation,
  loadTasks,
  TaskQueryError,
} from "@/lib/task-read-model";

const organizationId = "10000000-0000-4000-8000-000000000001";
const membershipId = "20000000-0000-4000-8000-000000000001";
const taskId = "30000000-0000-4000-8000-000000000001";
const otherTaskId = "30000000-0000-4000-8000-000000000002";
const past = "2020-01-01T00:00:00+00:00";
const future = "2090-01-01T00:00:00+00:00";

function taskRow(overrides: Record<string, unknown> = {}) {
  return {
    task_id: taskId,
    title: "Prepare campaign proof",
    description: "Coordinate the final review.",
    status: "open",
    priority: "urgent",
    due_at: past,
    is_overdue: true,
    assignee_display_name: "Atlas Owner",
    has_assignee: true,
    related_entity_type: "campaign",
    related_display_label: "Fall Campaign",
    origin: "manual",
    created_at: past,
    updated_at: past,
    completed_at: null,
    canceled_at: null,
    can_start: true,
    can_return_to_open: false,
    can_complete: true,
    can_cancel: true,
    can_reassign: true,
    can_edit_details: true,
    can_change_due_at: true,
    can_change_priority: true,
    can_change_relation: true,
    ...overrides,
  };
}

function context(role = "owner", id = membershipId) {
  return {
    organizationId,
    membership: { id, role },
    supabase: { rpc: mocks.rpc },
  };
}

beforeEach(() => {
  mocks.rpc.mockReset().mockResolvedValue({ data: [], error: null });
  mocks.getCurrentContext.mockReset().mockResolvedValue(context());
});

describe("Task read model", () => {
  it("loads the exact safe row through one trusted RPC", async () => {
    mocks.rpc.mockResolvedValue({ data: [taskRow()], error: null });
    await expect(loadTasks()).resolves.toEqual([
      expect.objectContaining({
        taskId,
        dueAt: "2020-01-01T00:00:00.000Z",
        relatedDisplayLabel: "Fall Campaign",
        isOverdue: true,
      }),
    ]);
    expect(mocks.getCurrentContext).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith("get_secure_tasks", {
      p_org_id: organizationId,
      p_scope: "active",
      p_limit: 100,
    });
  });

  it("accepts a null-prototype database row", async () => {
    const row = Object.assign(Object.create(null), taskRow());
    mocks.rpc.mockResolvedValue({ data: [row], error: null });
    await expect(loadTasks()).resolves.toHaveLength(1);
  });

  it("accepts service-occurrence origin with its safe label and immutable relation", async () => {
    mocks.rpc.mockResolvedValue({
      data: [taskRow({
        origin: "service_occurrence",
        related_entity_type: "service_obligation_occurrence",
        related_display_label: "Weekly Report — 2026-08-09",
        can_change_relation: false,
      })],
      error: null,
    });
    await expect(loadTasks()).resolves.toEqual([
      expect.objectContaining({
        origin: "service_occurrence",
        relatedEntityType: "service_obligation_occurrence",
        relatedDisplayLabel: "Weekly Report — 2026-08-09",
        capabilities: expect.objectContaining({ canChangeRelation: false }),
      }),
    ]);
  });

  it("accepts a personal Phase G Task with a safely hidden relation and no command grants", async () => {
    mocks.rpc.mockResolvedValue({
      data: [taskRow({
        related_entity_type: null,
        related_display_label: null,
        can_start: false,
        can_return_to_open: false,
        can_complete: false,
        can_cancel: false,
        can_reassign: false,
        can_edit_details: false,
        can_change_due_at: false,
        can_change_priority: false,
        can_change_relation: false,
      })],
      error: null,
    });
    await expect(loadTasks()).resolves.toEqual([
      expect.objectContaining({
        relatedEntityType: null,
        relatedDisplayLabel: null,
        capabilities: {
          canStart: false,
          canReturnToOpen: false,
          canComplete: false,
          canCancel: false,
          canReassign: false,
          canEditDetails: false,
          canChangeDueAt: false,
          canChangePriority: false,
          canChangeRelation: false,
        },
      }),
    ]);
  });

  it.each([
    ["malformed UUID", { task_id: "NOT-A-UUID" }],
    ["unknown status", { status: "blocked" }],
    ["unknown priority", { priority: "low" }],
    ["unknown origin", { origin: "browser" }],
    ["ambiguous timestamp", { due_at: "2090-01-01T00:00:00", is_overdue: false }],
    ["unsafe title", { title: "<script>" }],
    ["unsafe label", { related_display_label: taskId }],
    ["terminal overdue", {
      status: "completed", completed_at: past, due_at: past, is_overdue: true,
      can_start: false, can_complete: false, can_cancel: false,
      can_reassign: false, can_edit_details: false, can_change_due_at: false,
      can_change_priority: false, can_change_relation: false,
    }],
    ["mismatched assignee display", { has_assignee: false }],
    ["mismatched relation label", { related_display_label: null }],
    ["impossible lifecycle", { status: "completed", completed_at: null }],
    ["incorrect capability", { can_start: false }],
  ])("rejects %s", async (_label, override) => {
    mocks.rpc.mockResolvedValue({ data: [taskRow(override)], error: null });
    await expect(loadTasks()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it.each([
    ["extra data", () => ({ ...taskRow(), organization_id: organizationId })],
    ["inherited data", () => Object.assign(Object.create({ organization_id: organizationId }), taskRow())],
    ["symbol data", () => Object.assign(taskRow(), { [Symbol("receipt_id")]: taskId })],
    ["accessor data", () => {
      const row = taskRow();
      Object.defineProperty(row, "title", { enumerable: true, get: () => "Unsafe" });
      return row;
    }],
    ["non-enumerable data", () => {
      const row = taskRow();
      Object.defineProperty(row, "title", { enumerable: false, value: "Hidden" });
      return row;
    }],
  ])("rejects rows with %s", async (_label, makeRow) => {
    mocks.rpc.mockResolvedValue({ data: [makeRow()], error: null });
    await expect(loadTasks()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("rejects duplicate Task IDs", async () => {
    mocks.rpc.mockResolvedValue({ data: [taskRow(), taskRow()], error: null });
    await expect(loadTasks()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("rejects rows beyond the requested bound", async () => {
    mocks.rpc.mockResolvedValue({
      data: [taskRow(), taskRow({ task_id: otherTaskId })],
      error: null,
    });
    await expect(loadTasks("active", 1)).rejects.toBeInstanceOf(TaskQueryError);
  });

  it.each([0, 201, 1.5, Number.NaN])("rejects invalid limit %s before context", async (limit) => {
    await expect(loadTasks("active", limit)).rejects.toBeInstanceOf(TaskQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
  });

  it("rejects an unknown scope before context", async () => {
    await expect(loadTasks("mine" as never)).rejects.toBeInstanceOf(TaskQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
  });

  it("rejects incorrectly ordered active rows", async () => {
    mocks.rpc.mockResolvedValue({
      data: [
        taskRow({ priority: "normal" }),
        taskRow({ task_id: otherTaskId, priority: "urgent" }),
      ],
      error: null,
    });
    await expect(loadTasks()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("accepts deterministic priority, overdue, due-date ordering", async () => {
    mocks.rpc.mockResolvedValue({
      data: [
        taskRow(),
        taskRow({
          task_id: otherTaskId,
          priority: "high",
          due_at: future,
          is_overdue: false,
        }),
      ],
      error: null,
    });
    await expect(loadTasks()).resolves.toHaveLength(2);
  });

  it("validates completed scope and recent-first ordering", async () => {
    const terminal = (id: string, completedAt: string) => taskRow({
      task_id: id,
      status: "completed",
      due_at: null,
      is_overdue: false,
      completed_at: completedAt,
      can_start: false,
      can_return_to_open: false,
      can_complete: false,
      can_cancel: false,
      can_reassign: false,
      can_edit_details: false,
      can_change_due_at: false,
      can_change_priority: false,
      can_change_relation: false,
    });
    mocks.rpc.mockResolvedValue({
      data: [terminal(taskId, past), terminal(otherTaskId, future)],
      error: null,
    });
    await expect(loadTasks("completed")).rejects.toBeInstanceOf(TaskQueryError);
  });

  it.each([
    ["sales_manager", "payment_receipt"],
    ["finance", "artwork_package"],
    ["designer", "advertiser"],
    ["salesperson", "production_package"],
  ])("rejects a %s row with disallowed %s disclosure", async (role, relation) => {
    mocks.getCurrentContext.mockResolvedValue(context(role));
    mocks.rpc.mockResolvedValue({
      data: [taskRow({ related_entity_type: relation })],
      error: null,
    });
    await expect(loadTasks()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("accepts a safely unavailable relation as two null fields", async () => {
    mocks.getCurrentContext.mockResolvedValue(context("sales_manager"));
    mocks.rpc.mockResolvedValue({
      data: [taskRow({ related_entity_type: null, related_display_label: null })],
      error: null,
    });
    await expect(loadTasks()).resolves.toHaveLength(1);
  });

  it("redacts database failures", async () => {
    mocks.rpc.mockResolvedValue({
      data: null,
      error: { code: "XX000", message: "receipt_id secret SQLSTATE" },
    });
    const error = await loadTasks().catch((caught) => caught);
    expect(error).toEqual(new TaskQueryError());
    expect(String(error)).not.toContain("receipt_id");
  });

  it("rejects an untrusted context role before RPC", async () => {
    mocks.getCurrentContext.mockResolvedValue(context("advertiser"));
    await expect(loadTasks()).rejects.toBeInstanceOf(TaskQueryError);
    expect(mocks.rpc).not.toHaveBeenCalled();
  });
});

describe("Task assignable Membership projection", () => {
  const memberRow = (overrides: Record<string, unknown> = {}) => ({
    membership_id: membershipId,
    display_name: "Atlas Owner",
    role: "owner",
    ...overrides,
  });

  it("loads existing-Task options with one exact trusted RPC", async () => {
    mocks.rpc.mockResolvedValue({ data: [memberRow()], error: null });
    await expect(loadTaskAssignableMembers(taskId)).resolves.toEqual([{
      membershipId,
      displayName: "Atlas Owner",
      role: "owner",
    }]);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith("get_task_assignable_members", {
      p_org_id: organizationId,
      p_task_id: taskId,
    });
  });

  it("loads creation options through the separate narrow RPC", async () => {
    mocks.rpc.mockResolvedValue({ data: [memberRow()], error: null });
    await expect(loadTaskAssignableMembersForCreation()).resolves.toHaveLength(1);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith(
      "get_task_assignable_members_for_creation",
      { p_org_id: organizationId },
    );
  });

  it("accepts null-prototype option rows", async () => {
    mocks.rpc.mockResolvedValue({
      data: [Object.assign(Object.create(null), memberRow())],
      error: null,
    });
    await expect(loadTaskAssignableMembersForCreation()).resolves.toHaveLength(1);
  });

  it.each([
    ["owner", "finance"],
    ["administrator", "salesperson"],
    ["sales_manager", "designer"],
    ["finance", "finance"],
    ["designer", "designer"],
  ])("accepts %s assignment disclosure for %s", async (actorRole, targetRole) => {
    mocks.getCurrentContext.mockResolvedValue(context(actorRole));
    mocks.rpc.mockResolvedValue({ data: [memberRow({ role: targetRole })], error: null });
    await expect(loadTaskAssignableMembersForCreation()).resolves.toHaveLength(1);
  });

  it.each([
    ["sales_manager", "finance"],
    ["finance", "salesperson"],
    ["designer", "sales_manager"],
    ["salesperson", "owner"],
  ])("rejects %s assignment disclosure for %s", async (actorRole, targetRole) => {
    mocks.getCurrentContext.mockResolvedValue(context(actorRole));
    mocks.rpc.mockResolvedValue({ data: [memberRow({ role: targetRole })], error: null });
    await expect(loadTaskAssignableMembersForCreation()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("allows Salesperson to receive only their own Membership", async () => {
    mocks.getCurrentContext.mockResolvedValue(context("salesperson"));
    mocks.rpc.mockResolvedValue({ data: [memberRow({ role: "salesperson" })], error: null });
    await expect(loadTaskAssignableMembersForCreation()).resolves.toHaveLength(1);
    mocks.rpc.mockResolvedValue({
      data: [memberRow({
        membership_id: "20000000-0000-4000-8000-000000000002",
        role: "salesperson",
      })],
      error: null,
    });
    await expect(loadTaskAssignableMembersForCreation()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it.each([
    ["email", () => ({ ...memberRow(), email: "secret@example.com" })],
    ["user ID", () => ({ ...memberRow(), user_id: taskId })],
    ["profile ID", () => ({ ...memberRow(), profile_id: taskId })],
    ["symbol", () => Object.assign(memberRow(), { [Symbol("email")]: "secret" })],
    ["accessor", () => {
      const row = memberRow();
      Object.defineProperty(row, "display_name", {
        enumerable: true,
        get: () => "Secret",
      });
      return row;
    }],
  ])("rejects option rows containing %s", async (_label, makeRow) => {
    mocks.rpc.mockResolvedValue({ data: [makeRow()], error: null });
    await expect(loadTaskAssignableMembersForCreation()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("rejects malformed Membership UUIDs and duplicate options", async () => {
    mocks.rpc.mockResolvedValue({
      data: [memberRow(), memberRow()],
      error: null,
    });
    await expect(loadTaskAssignableMembersForCreation()).rejects.toBeInstanceOf(TaskQueryError);
    mocks.rpc.mockResolvedValue({
      data: [memberRow({ membership_id: "BAD" })],
      error: null,
    });
    await expect(loadTaskAssignableMembersForCreation()).rejects.toBeInstanceOf(TaskQueryError);
  });

  it("rejects malformed Task identity before trusted context", async () => {
    await expect(loadTaskAssignableMembers("BAD")).rejects.toBeInstanceOf(TaskQueryError);
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
  });

  it("redacts option RPC errors", async () => {
    mocks.rpc.mockResolvedValue({
      data: null,
      error: { message: "user_id secret", code: "XX000" },
    });
    const error = await loadTaskAssignableMembers(taskId).catch((caught) => caught);
    expect(error.message).toBe("Tasks could not be loaded.");
  });
});
