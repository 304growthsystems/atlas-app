import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  rpc: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));

import {
  loadTaskOperationalFollowUp,
  TaskOperationalFollowUpQueryError,
} from "@/lib/task-operational-follow-up";

const organizationId = "10000000-0000-4000-8000-000000000001";
const membershipId = "20000000-0000-4000-8000-000000000001";
const taskId = "30000000-0000-4000-8000-000000000001";
const taskId2 = "30000000-0000-4000-8000-000000000002";
const taskId3 = "30000000-0000-4000-8000-000000000003";
const past = "2020-01-01T00:00:00+00:00";
const olderPast = "2019-01-01T00:00:00+00:00";
const future = "2090-01-01T00:00:00+00:00";

function row(overrides: Record<string, unknown> = {}) {
  return {
    task_id: taskId,
    correlation_key: `cc1_${"d".repeat(64)}`,
    urgency_window: "immediate",
    title: "Escalate campaign proof",
    title_redacted: false,
    status: "open",
    priority: "urgent",
    due_at: future,
    is_overdue: false,
    assignee_inactive: false,
    assignee_display_name: "Atlas Owner",
    related_entity_type: "campaign",
    related_display_label: "Fall Campaign",
    origin: "manual",
    created_at: past,
    can_reassign: true,
    can_complete: true,
    ...overrides,
  };
}

function context(role = "owner") {
  return {
    organizationId,
    membership: { id: membershipId, role },
    supabase: { rpc: mocks.rpc },
  };
}

beforeEach(() => {
  mocks.rpc.mockReset().mockResolvedValue({ data: [], error: null });
  mocks.getCurrentContext.mockReset().mockResolvedValue(context());
});

describe("Task operational follow-up", () => {
  it("loads the exact safe shape through one trusted RPC", async () => {
    mocks.rpc.mockResolvedValue({ data: [row()], error: null });

    await expect(loadTaskOperationalFollowUp()).resolves.toEqual([{
      taskId,
      correlationKey: `cc1_${"d".repeat(64)}`,
      urgencyWindow: "immediate",
      title: "Escalate campaign proof",
      titleRedacted: false,
      status: "open",
      priority: "urgent",
      dueAt: "2090-01-01T00:00:00.000Z",
      isOverdue: false,
      assigneeInactive: false,
      assigneeDisplayName: "Atlas Owner",
      relatedEntityType: "campaign",
      relatedDisplayLabel: "Fall Campaign",
      origin: "manual",
      createdAt: "2020-01-01T00:00:00.000Z",
      capabilities: { canReassign: true, canComplete: true },
    }]);
    expect(mocks.getCurrentContext).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith(
      "get_command_center_task_follow_up",
      { p_org_id: organizationId, p_limit: 100 },
    );
  });

  it("accepts a null-prototype row", async () => {
    mocks.rpc.mockResolvedValue({
      data: [Object.assign(Object.create(null), row())],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(1);
  });

  it.each(["open", "in_progress"])("accepts active status %s", async (status) => {
    mocks.rpc.mockResolvedValue({ data: [row({ status })], error: null });
    await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(1);
  });

  it.each(["normal", "high", "urgent"])("accepts priority %s", async (priority) => {
    const inactive = priority !== "urgent";
    mocks.rpc.mockResolvedValue({
      data: [row({
        priority,
        due_at: null,
        assignee_inactive: inactive,
        assignee_display_name: inactive ? "Former Member (inactive)" : "Atlas Owner",
      })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(1);
  });

  it.each(["manual", "from_attention", "automation_handoff"])(
    "accepts origin %s without exposing lineage keys",
    async (origin) => {
      mocks.rpc.mockResolvedValue({ data: [row({ origin })], error: null });
      await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(1);
    },
  );

  it("accepts service-occurrence origin with immutable-relation capability", async () => {
    mocks.rpc.mockResolvedValue({
      data: [row({ origin: "service_occurrence", can_reassign: true })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(1);
  });

  it.each([
    "campaign",
    "advertiser",
    "opportunity",
    "placement",
    "artwork_package",
    "payment_receipt",
    "production_package",
    "printer_submission",
    "client",
    "client_service",
    "service_obligation",
    "service_obligation_occurrence",
  ])("accepts safe Owner relation taxonomy %s", async (relatedEntityType) => {
    mocks.rpc.mockResolvedValue({
      data: [row({ related_entity_type: relatedEntityType })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(1);
  });

  it.each([
    ["malformed UUID", { task_id: "not-a-uuid" }],
    ["malformed due timestamp", { due_at: "2090-01-01T00:00:00" }],
    ["malformed created timestamp", { created_at: "2020-01-01" }],
    ["terminal lifecycle", { status: "completed" }],
    ["unknown priority", { priority: "critical" }],
    ["unknown origin", { origin: "browser" }],
    ["overdue without a due date", { is_overdue: true, due_at: null }],
    ["inactive assignee without a display", {
      priority: "normal", due_at: null, assignee_inactive: true, assignee_display_name: null,
    }],
    ["inactive assignee without safe suffix", {
      priority: "normal", due_at: null, assignee_inactive: true,
    }],
    ["non-follow-up Task", { priority: "normal", due_at: future }],
    ["mismatched relation pair", { related_display_label: null }],
    ["false reassignment capability", { can_reassign: false }],
    ["false completion capability", { can_complete: false }],
    ["unsafe title", { title: "<script>" }],
    ["unsafe relation label", { related_display_label: `Receipt ${taskId}` }],
    ["unsafe assignee email", { assignee_display_name: "owner@example.com" }],
  ])("rejects %s", async (_label, override) => {
    mocks.rpc.mockResolvedValue({ data: [row(override)], error: null });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });

  it.each([
    ["UUID", `Escalate ${taskId}`],
    ["internal token", "Investigate SQLSTATE failure"],
    ["attention key", `Escalate oa1_${"a".repeat(64)}`],
    ["hash", `Checksum ${"b".repeat(64)}`],
    ["bare SQLSTATE code", "Investigate database error 23505"],
    ["Storage locator", "Review artwork-assets/organizations/private"],
    ["email", "Contact owner@example.com"],
  ])("redacts a %s in an otherwise valid Task title", async (_label, title) => {
    mocks.rpc.mockResolvedValue({ data: [row({ title })], error: null });

    await expect(loadTaskOperationalFollowUp()).resolves.toEqual([
      expect.objectContaining({ title: "Restricted Task follow-up" }),
    ]);
  });

  it.each([
    ["extra", () => ({ ...row(), organization_id: organizationId })],
    ["inherited", () => Object.assign(Object.create({ organization_id: organizationId }), row())],
    ["accessor", () => {
      const candidate = row();
      Object.defineProperty(candidate, "title", {
        enumerable: true,
        get: () => "Accessor title",
      });
      return candidate;
    }],
    ["non-enumerable", () => {
      const candidate = row();
      Object.defineProperty(candidate, "title", {
        enumerable: false,
        value: "Hidden title",
      });
      return candidate;
    }],
    ["symbol", () => Object.assign(row(), { [Symbol("attention_key")]: "hidden" })],
  ])("rejects %s row fields", async (_label, makeRow) => {
    mocks.rpc.mockResolvedValue({ data: [makeRow()], error: null });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });

  it("rejects duplicate Task IDs", async () => {
    mocks.rpc.mockResolvedValue({ data: [row(), row()], error: null });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });

  it("accepts the full deterministic ordering", async () => {
    mocks.rpc.mockResolvedValue({
      data: [
        row({ due_at: olderPast, is_overdue: true }),
        row({ task_id: taskId2, due_at: past, is_overdue: true }),
        row({
          task_id: taskId3,
          priority: "normal",
          due_at: null,
          assignee_inactive: true,
          assignee_display_name: "Former Member (inactive)",
        }),
        row({
          task_id: "30000000-0000-4000-8000-000000000004",
          due_at: future,
          assignee_display_name: null,
          created_at: olderPast,
        }),
        row({
          task_id: "30000000-0000-4000-8000-000000000005",
          due_at: null,
          assignee_display_name: null,
        }),
      ],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).resolves.toHaveLength(5);
  });

  it("rejects wrong ordering between follow-up classes", async () => {
    mocks.rpc.mockResolvedValue({
      data: [
        row({ due_at: null }),
        row({ task_id: taskId2, due_at: past, is_overdue: true }),
      ],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });

  it("rejects wrong due, creation, and UUID tie-break ordering", async () => {
    const cases = [
      [
        row({ task_id: taskId2, due_at: past, is_overdue: true }),
        row({ due_at: olderPast, is_overdue: true }),
      ],
      [
        row({ task_id: taskId2, due_at: null, created_at: past }),
        row({ due_at: null, created_at: olderPast }),
      ],
      [
        row({ task_id: taskId2, due_at: null }),
        row({ due_at: null }),
      ],
    ];
    for (const data of cases) {
      mocks.rpc.mockResolvedValueOnce({ data, error: null });
      await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
        TaskOperationalFollowUpQueryError,
      );
    }
  });

  it.each([
    ["finance", "production_package"],
    ["sales_manager", "payment_receipt"],
    ["designer", "payment_receipt"],
    ["salesperson", "production_package"],
  ])("rejects %s disclosure of %s", async (role, relatedEntityType) => {
    mocks.getCurrentContext.mockResolvedValue(context(role));
    mocks.rpc.mockResolvedValue({
      data: [row({ related_entity_type: relatedEntityType })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });

  it.each([0, 201, null, 1.5, Number.NaN])("rejects invalid limit %s", async (limit) => {
    await expect(loadTaskOperationalFollowUp(limit as number)).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
    expect(mocks.getCurrentContext).not.toHaveBeenCalled();
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("passes exact limits and rejects a row count above the requested limit", async () => {
    await loadTaskOperationalFollowUp(1);
    expect(mocks.rpc).toHaveBeenLastCalledWith(
      "get_command_center_task_follow_up",
      { p_org_id: organizationId, p_limit: 1 },
    );
    await loadTaskOperationalFollowUp(200);
    expect(mocks.rpc).toHaveBeenLastCalledWith(
      "get_command_center_task_follow_up",
      { p_org_id: organizationId, p_limit: 200 },
    );

    mocks.rpc.mockResolvedValue({
      data: [row(), row({ task_id: taskId2 })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp(1)).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });

  it.each([
    { organizationId: "browser-org", membership: { id: membershipId, role: "owner" } },
    { organizationId, membership: { id: "browser-member", role: "owner" } },
    { organizationId, membership: { id: membershipId, role: "advertiser" } },
  ])("rejects an untrusted current context", async (untrusted) => {
    mocks.getCurrentContext.mockResolvedValue({
      ...untrusted,
      supabase: { rpc: mocks.rpc },
    });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("redacts raw context and RPC errors", async () => {
    mocks.getCurrentContext.mockRejectedValueOnce(new Error("secret context"));
    let error = await loadTaskOperationalFollowUp().catch((caught) => caught);
    expect(error).toBeInstanceOf(Error);
    expect(String(error)).not.toContain("secret context");

    mocks.getCurrentContext.mockResolvedValue(context());
    mocks.rpc.mockResolvedValue({ data: null, error: { message: "receipt_id secret" } });
    error = await loadTaskOperationalFollowUp().catch((caught) => caught);
    expect(error).toBeInstanceOf(TaskOperationalFollowUpQueryError);
    expect(String(error)).not.toContain("receipt_id secret");
  });

  it("requires an explicit authoritative redaction marker for fixed titles", async () => {
    mocks.rpc.mockResolvedValue({
      data: [row({
        title: "Restricted Task follow-up",
        title_redacted: true,
      })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).resolves.toEqual([
      expect.objectContaining({
        title: "Restricted Task follow-up",
        titleRedacted: true,
      }),
    ]);

    mocks.rpc.mockResolvedValue({
      data: [row({ title: "Different fixed title", title_redacted: true })],
      error: null,
    });
    await expect(loadTaskOperationalFollowUp()).rejects.toBeInstanceOf(
      TaskOperationalFollowUpQueryError,
    );
  });
});
