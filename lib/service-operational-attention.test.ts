import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import { ApplicationQueryError } from "@/lib/query";
import {
  loadServiceOperationalAttention,
  type ServiceOperationalAttentionRawRow,
} from "./service-operational-attention";

const mockedContext = vi.mocked(getCurrentContext);
const organizationId = "10000000-0000-4000-8000-000000000001";
const clientId = "20000000-0000-4000-8000-000000000001";
const clientServiceId = "30000000-0000-4000-8000-000000000001";
const obligationId = "40000000-0000-4000-8000-000000000001";
const occurrenceId = "50000000-0000-4000-8000-000000000001";
const membershipId = "60000000-0000-4000-8000-000000000001";
const attentionKey = `soa1_${"a".repeat(64)}`;

function occurrenceRow(
  overrides: Partial<ServiceOperationalAttentionRawRow> = {},
): ServiceOperationalAttentionRawRow {
  return {
    attention_key: attentionKey,
    correlation_key: `cc1_${"c".repeat(64)}`,
    urgency_window: "immediate",
    condition_code: "service_occurrence_overdue",
    severity: "action_required",
    queue_scope: "organization",
    subject_type: "service_obligation_occurrence",
    subject_id: occurrenceId,
    client_id: clientId,
    client_service_id: clientServiceId,
    service_obligation_id: obligationId,
    display_title: "Monthly Website Review is overdue",
    context_label: "Atlas Client",
    display_detail: "Atlas Client · Website Care · scheduled 2026-08-12",
    scheduled_on: "2026-08-12",
    days_relative: -2,
    has_active_task_handoff: false,
    active_task_handoff_status: null,
    active_task_handoff_title: null,
    active_task_handoff_assignee_display_name: null,
    action_code: "service_obligation_review",
    can_act: true,
    ...overrides,
  };
}

function dueTodayRow(
  overrides: Partial<ServiceOperationalAttentionRawRow> = {},
) {
  return occurrenceRow({
    attention_key: `soa1_${"b".repeat(64)}`,
    condition_code: "service_occurrence_due_today",
    display_title: "Monthly Website Review is due today",
    display_detail: "Atlas Client · Website Care · scheduled 2026-08-14",
    scheduled_on: "2026-08-14",
    days_relative: 0,
    ...overrides,
  });
}

function configurationRow(
  overrides: Partial<ServiceOperationalAttentionRawRow> = {},
) {
  return occurrenceRow({
    attention_key: `soa1_${"c".repeat(64)}`,
    condition_code: "service_operational_timezone_invalid",
    severity: "critical",
    queue_scope: "organization",
    subject_type: "organization_configuration",
    subject_id: "70000000-0000-4000-8000-000000000001",
    client_id: null,
    client_service_id: null,
    service_obligation_id: null,
    display_title: "Service attention timezone needs review",
    display_detail: "Service due dates cannot be evaluated until the organization timezone is corrected.",
    scheduled_on: null,
    days_relative: null,
    action_code: "service_configuration_review",
    can_act: true,
    ...overrides,
  });
}

function context(
  data: unknown,
  role = "owner",
  error: unknown = null,
) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mockedContext.mockResolvedValue({
    organizationId,
    membership: { id: membershipId, role, status: "active" },
    supabase: { rpc },
  } as never);
  return rpc;
}

function expectQueryFailure(promise: Promise<unknown>) {
  return expect(promise).rejects.toMatchObject({
    name: "ApplicationQueryError",
    message: "APPLICATION_QUERY_FAILED",
    operation: "service operational attention",
  });
}

describe("Service Operational Attention server-only loader", () => {
  beforeEach(() => vi.clearAllMocks());

  it("accepts the exact overdue row and uses exactly one bounded RPC", async () => {
    const rpc = context([occurrenceRow()]);
    await expect(loadServiceOperationalAttention()).resolves.toEqual([{
      attentionKey,
      correlationKey: `cc1_${"c".repeat(64)}`,
      urgencyWindow: "immediate",
      conditionCode: "service_occurrence_overdue",
      severity: "action_required",
      queueScope: "organization",
      subject: { type: "service_obligation_occurrence", id: occurrenceId },
      navigation: { clientId, clientServiceId, serviceObligationId: obligationId },
      display: {
        title: "Monthly Website Review is overdue",
        contextLabel: "Atlas Client",
        detail: "Atlas Client · Website Care · scheduled 2026-08-12",
      },
      scheduledOn: "2026-08-12",
      daysRelative: -2,
      activeTaskHandoff: null,
      actionCode: "service_obligation_review",
      canAct: true,
    }]);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_command_center_service_attention", {
      p_org_id: organizationId,
      p_limit: 100,
    });
  });

  it("accepts a due-today row", async () => {
    context([dueTodayRow()]);
    const [row] = await loadServiceOperationalAttention();
    expect(row).toMatchObject({
      conditionCode: "service_occurrence_due_today",
      scheduledOn: "2026-08-14",
      daysRelative: 0,
    });
  });

  it("accepts the owner configuration row", async () => {
    context([configurationRow()]);
    await expect(loadServiceOperationalAttention()).resolves.toEqual([
      expect.objectContaining({
        conditionCode: "service_operational_timezone_invalid",
        severity: "critical",
        navigation: {
          clientId: null,
          clientServiceId: null,
          serviceObligationId: null,
        },
      }),
    ]);
  });

  it("accepts one bounded active Task handoff tuple", async () => {
    context([occurrenceRow({
      has_active_task_handoff: true,
      active_task_handoff_status: "in_progress",
      active_task_handoff_title: "Coordinate the monthly review",
      active_task_handoff_assignee_display_name: "Avery Administrator",
    })]);
    const [row] = await loadServiceOperationalAttention();
    expect(row.activeTaskHandoff).toEqual({
      status: "in_progress",
      title: "Coordinate the monthly review",
      assigneeDisplayName: "Avery Administrator",
    });
    expect(JSON.stringify(row)).not.toMatch(/taskId|membershipId|profileId/);
  });

  it("accepts an unassigned active Task handoff", async () => {
    context([occurrenceRow({
      has_active_task_handoff: true,
      active_task_handoff_status: "open",
      active_task_handoff_title: "Assign the monthly review",
    })]);
    const [row] = await loadServiceOperationalAttention();
    expect(row.activeTaskHandoff?.assigneeDisplayName).toBeNull();
  });

  it.each([
    { has_active_task_handoff: true },
    { has_active_task_handoff: false, active_task_handoff_status: "open" },
    { has_active_task_handoff: true, active_task_handoff_status: "completed",
      active_task_handoff_title: "Completed task" },
    { has_active_task_handoff: true, active_task_handoff_status: "open",
      active_task_handoff_title: null },
  ])("rejects malformed partial handoff tuples %#", async (override) => {
    context([occurrenceRow(override as never)]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it.each([
    ["unsafe title", { display_title: "<unsafe>" }],
    ["unsafe detail", { display_detail: "Open https://internal.example" }],
    ["internal detail", { display_detail: "membership_id is hidden" }],
    ["UUID detail", { display_detail: `Task ${membershipId}` }],
    ["unsafe assignee", {
      has_active_task_handoff: true,
      active_task_handoff_status: "open",
      active_task_handoff_title: "Coordinate review",
      active_task_handoff_assignee_display_name: "private@example.com",
    }],
  ])("rejects %s", async (_label, override) => {
    context([occurrenceRow(override as never)]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it.each([
    ["unknown condition", { condition_code: "service_paused" }],
    ["unknown severity", { severity: "warning" }],
    ["unknown action", { action_code: "open_url" }],
    ["malformed date", { scheduled_on: "2026-02-30" }],
    ["noncanonical date", { scheduled_on: "08/14/2026" }],
    ["malformed UUID", { subject_id: "not-a-uuid" }],
    ["uppercase UUID", {
      client_id: "abcdef00-0000-4000-8000-000000000001".toUpperCase(),
    }],
    ["wrong overdue days", { days_relative: 0 }],
    ["wrong today days", { condition_code: "service_occurrence_due_today",
      display_title: "Monthly Website Review is due today", days_relative: -1 }],
  ])("rejects %s", async (_label, override) => {
    context([occurrenceRow(override as never)]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects an extra key", async () => {
    context([{ ...occurrenceRow(), task_id: membershipId }]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects a missing key", async () => {
    const { can_act: ignored, ...row } = occurrenceRow();
    void ignored;
    context([row]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("accepts a null-prototype row and rejects a custom prototype", async () => {
    context([Object.assign(Object.create(null), occurrenceRow())]);
    await expect(loadServiceOperationalAttention()).resolves.toHaveLength(1);

    context([Object.assign(Object.create({ inherited: true }), occurrenceRow())]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects an accessor-backed field", async () => {
    const row = occurrenceRow();
    Object.defineProperty(row, "display_title", {
      enumerable: true,
      get: () => "Monthly Website Review is overdue",
    });
    context([row]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects a non-enumerable field", async () => {
    const row = occurrenceRow();
    Object.defineProperty(row, "display_title", { enumerable: false });
    context([row]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects symbol keys", async () => {
    const row = Object.assign(occurrenceRow(), { [Symbol("hidden")]: true });
    context([row]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects duplicate attention keys", async () => {
    context([occurrenceRow(), dueTodayRow({ attention_key: attentionKey })]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects out-of-order priority, date, and UUID ties", async () => {
    context([dueTodayRow(), occurrenceRow()]);
    await expectQueryFailure(loadServiceOperationalAttention());

    context([
      occurrenceRow({ scheduled_on: "2026-08-13", days_relative: -1 }),
      occurrenceRow({ attention_key: `soa1_${"d".repeat(64)}` }),
    ]);
    await expectQueryFailure(loadServiceOperationalAttention());

    context([
      occurrenceRow({
        attention_key: `soa1_${"e".repeat(64)}`,
        subject_id: "50000000-0000-4000-8000-000000000002",
      }),
      occurrenceRow(),
    ]);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("rejects excess rows before row validation", async () => {
    context(Array.from({ length: 201 }, () => null));
    await expectQueryFailure(loadServiceOperationalAttention(200));
  });

  it.each([null, {}, "rows", { data: [] }])(
    "rejects malformed RPC data %#",
    async (data) => {
      context(data);
      await expectQueryFailure(loadServiceOperationalAttention());
    },
  );

  it.each([null, 0, 201, 1.5, Number.NaN])(
    "rejects invalid limit %s before context",
    async (limit) => {
      await expectQueryFailure(loadServiceOperationalAttention(limit as number));
      expect(mockedContext).not.toHaveBeenCalled();
    },
  );

  it("passes valid edge limits", async () => {
    const rpc = context([]);
    await loadServiceOperationalAttention(1);
    expect(rpc).toHaveBeenLastCalledWith(
      "get_command_center_service_attention",
      expect.objectContaining({ p_limit: 1 }),
    );
    await loadServiceOperationalAttention(200);
    expect(rpc).toHaveBeenLastCalledWith(
      "get_command_center_service_attention",
      expect.objectContaining({ p_limit: 200 }),
    );
  });

  it.each(["owner", "administrator"])(
    "accepts direct occurrence action projection for %s",
    async (role) => {
      context([occurrenceRow()], role);
      await expect(loadServiceOperationalAttention()).resolves.toHaveLength(1);
    },
  );

  it("accepts read-only organization scope for Sales Manager", async () => {
    context([occurrenceRow({ can_act: false })], "sales_manager");
    const [row] = await loadServiceOperationalAttention();
    expect(row.canAct).toBe(false);
    expect(row.queueScope).toBe("organization");
  });

  it("accepts only read-only personal scope for Salesperson", async () => {
    context([occurrenceRow({ queue_scope: "personal", can_act: false })], "salesperson");
    await expect(loadServiceOperationalAttention()).resolves.toHaveLength(1);

    context([occurrenceRow({ can_act: false })], "salesperson");
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it.each(["finance", "designer"])(
    "accepts an empty result and rejects service detail for %s",
    async (role) => {
      context([], role);
      await expect(loadServiceOperationalAttention()).resolves.toEqual([]);
      context([occurrenceRow({ can_act: false })], role);
      await expectQueryFailure(loadServiceOperationalAttention());
    },
  );

  it("denies external roles before the RPC", async () => {
    const rpc = context([], "advertiser");
    await expectQueryFailure(loadServiceOperationalAttention());
    expect(rpc).not.toHaveBeenCalled();
  });

  it("rejects role-incompatible configuration disclosure", async () => {
    context([configurationRow({ can_act: false })], "sales_manager");
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("maps RPC errors and thrown failures to the safe application query error", async () => {
    context(null, "owner", {
      code: "XX999",
      message: `private operation_id ${membershipId}`,
    });
    const error = await loadServiceOperationalAttention().catch((value) => value);
    expect(error).toBeInstanceOf(ApplicationQueryError);
    expect(JSON.stringify(error)).not.toContain(membershipId);

    const rpc = vi.fn().mockRejectedValue(new Error("private database failure"));
    mockedContext.mockResolvedValue({
      organizationId,
      membership: { id: membershipId, role: "owner", status: "active" },
      supabase: { rpc },
    } as never);
    await expectQueryFailure(loadServiceOperationalAttention());
  });

  it("maps trusted-context failure to the safe application query error", async () => {
    mockedContext.mockRejectedValue(new Error("private auth failure"));
    await expectQueryFailure(loadServiceOperationalAttention());
  });
});
