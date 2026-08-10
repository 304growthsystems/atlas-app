import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  rpc: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));

import {
  assignTask,
  cancelTask,
  completeTask,
  createTask,
  createTaskFromAttention,
  createTaskFromServiceOccurrence,
  returnTaskToOpen,
  startTask,
  updateTaskDetails,
  updateTaskDueAt,
  updateTaskPriority,
  updateTaskRelation,
} from "@/app/task-actions";
import type { TaskActionResult } from "@/app/task-actions";

const organizationId = "10000000-0000-4000-8000-000000000001";
const taskId = "2aaaaaaa-0000-4000-8000-000000000001";
const operationId = "3bbbbbbb-0000-4000-8000-000000000001";
const assigneeId = "4ccccccc-0000-4000-8000-000000000001";
const relationId = "5ddddddd-0000-4000-8000-000000000001";
const dueAt = "2090-01-01T00:00:00+00:00";
const attentionKey = `oa1_${"a".repeat(64)}`;
const occurrenceId = "6eeeeeee-0000-4000-8000-000000000001";

const resultRow = (overrides: Record<string, unknown> = {}) => ({
  task_id: taskId,
  status: "open",
  priority: "normal",
  assignee_membership_id: null,
  due_at: null,
  completed_at: null,
  canceled_at: null,
  updated_at: "2026-08-08T12:00:00+00:00",
  replayed: false,
  ...overrides,
});

const inputs = {
  create: {
    operationId,
    title: "Prepare campaign proof",
    description: null,
    priority: "normal",
    assigneeMembershipId: null,
    dueAt: null,
    relatedEntityType: null,
    relatedEntityId: null,
  },
  attention: {
    operationId,
    attentionKey,
    title: "Resolve campaign attention",
    description: null,
    priority: "high",
    assigneeMembershipId: assigneeId,
    dueAt,
  },
  occurrence: {
    operationId,
    occurrenceId,
    title: "Deliver the scheduled service",
    description: null,
    priority: "normal",
    assigneeMembershipId: null,
    dueAt: null,
  },
  lifecycle: { taskId, operationId },
  assignment: { taskId, operationId, assigneeMembershipId: assigneeId },
  due: { taskId, operationId, dueAt },
  priority: { taskId, operationId, priority: "urgent" },
  details: {
    taskId,
    operationId,
    updateTitle: false,
    title: null,
    updateDescription: true,
    description: null,
  },
  relation: {
    taskId,
    operationId,
    relatedEntityType: "campaign",
    relatedEntityId: relationId,
  },
} as const;

type Action = (input: unknown) => Promise<TaskActionResult>;
type ActionCase = {
  label: string;
  action: Action;
  input: Record<string, unknown>;
  rpc: string;
  args: Record<string, unknown>;
};

const cases: ActionCase[] = [
  {
    label: "createTask",
    action: createTask,
    input: inputs.create,
    rpc: "create_task",
    args: {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_title: inputs.create.title,
      p_description: null,
      p_priority: "normal",
      p_assignee_membership_id: null,
      p_due_at: null,
      p_related_entity_type: null,
      p_related_entity_id: null,
    },
  },
  {
    label: "createTaskFromAttention",
    action: createTaskFromAttention,
    input: inputs.attention,
    rpc: "create_task_from_attention",
    args: {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_attention_key: attentionKey,
      p_title: inputs.attention.title,
      p_description: null,
      p_priority: "high",
      p_assignee_membership_id: assigneeId,
      p_due_at: dueAt,
    },
  },
  {
    label: "createTaskFromServiceOccurrence",
    action: createTaskFromServiceOccurrence,
    input: inputs.occurrence,
    rpc: "create_task_from_service_occurrence",
    args: {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_service_obligation_occurrence_id: occurrenceId,
      p_title: inputs.occurrence.title,
      p_description: null,
      p_priority: "normal",
      p_assignee_membership_id: null,
      p_due_at: null,
    },
  },
  {
    label: "startTask",
    action: startTask,
    input: inputs.lifecycle,
    rpc: "start_task",
    args: { p_org_id: organizationId, p_task_id: taskId, p_operation_id: operationId },
  },
  {
    label: "returnTaskToOpen",
    action: returnTaskToOpen,
    input: inputs.lifecycle,
    rpc: "return_task_to_open",
    args: { p_org_id: organizationId, p_task_id: taskId, p_operation_id: operationId },
  },
  {
    label: "completeTask",
    action: completeTask,
    input: inputs.lifecycle,
    rpc: "complete_task",
    args: { p_org_id: organizationId, p_task_id: taskId, p_operation_id: operationId },
  },
  {
    label: "cancelTask",
    action: cancelTask,
    input: inputs.lifecycle,
    rpc: "cancel_task",
    args: { p_org_id: organizationId, p_task_id: taskId, p_operation_id: operationId },
  },
  {
    label: "assignTask",
    action: assignTask,
    input: inputs.assignment,
    rpc: "assign_task",
    args: {
      p_org_id: organizationId,
      p_task_id: taskId,
      p_operation_id: operationId,
      p_assignee_membership_id: assigneeId,
    },
  },
  {
    label: "updateTaskDueAt",
    action: updateTaskDueAt,
    input: inputs.due,
    rpc: "update_task_due_at",
    args: {
      p_org_id: organizationId,
      p_task_id: taskId,
      p_operation_id: operationId,
      p_due_at: dueAt,
    },
  },
  {
    label: "updateTaskPriority",
    action: updateTaskPriority,
    input: inputs.priority,
    rpc: "update_task_priority",
    args: {
      p_org_id: organizationId,
      p_task_id: taskId,
      p_operation_id: operationId,
      p_priority: "urgent",
    },
  },
  {
    label: "updateTaskDetails",
    action: updateTaskDetails,
    input: inputs.details,
    rpc: "update_task_details",
    args: {
      p_org_id: organizationId,
      p_task_id: taskId,
      p_operation_id: operationId,
      p_update_title: false,
      p_title: null,
      p_update_description: true,
      p_description: null,
    },
  },
  {
    label: "updateTaskRelation",
    action: updateTaskRelation,
    input: inputs.relation,
    rpc: "update_task_relation",
    args: {
      p_org_id: organizationId,
      p_task_id: taskId,
      p_operation_id: operationId,
      p_related_entity_type: "campaign",
      p_related_entity_id: relationId,
    },
  },
];

beforeEach(() => {
  mocks.rpc.mockReset().mockResolvedValue({ data: [resultRow()], error: null });
  mocks.context.mockReset().mockResolvedValue({
    organizationId,
    membership: { id: assigneeId, role: "owner" },
    supabase: { rpc: mocks.rpc },
  });
});

describe("controlled Task Server Actions", () => {
  it.each(cases)("$label uses trusted Organization and exactly one $rpc RPC", async (testCase) => {
    const response = await testCase.action(testCase.input);
    expect(response).toEqual(expect.objectContaining({
      ok: true,
      replayed: false,
      refreshRecommended: true,
    }));
    expect(mocks.context).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledWith(testCase.rpc, testCase.args);
  });

  it.each(cases)("$label surfaces exact replay as success", async (testCase) => {
    mocks.rpc.mockResolvedValue({
      data: [resultRow({ replayed: true })],
      error: null,
    });
    const response = await testCase.action(testCase.input);
    expect(response).toEqual(expect.objectContaining({
      ok: true,
      replayed: true,
      refreshRecommended: true,
    }));
  });

  it.each(cases)("$label accepts a null-prototype exact input", async (testCase) => {
    const input = Object.assign(Object.create(null), testCase.input);
    await expect(testCase.action(input)).resolves.toEqual(expect.objectContaining({ ok: true }));
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
  });

  it.each(cases)("$label rejects an extra browser authority field", async (testCase) => {
    const response = await testCase.action({ ...testCase.input, organizationId });
    expect(response).toEqual(expect.objectContaining({ ok: false, refreshRecommended: false }));
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each(cases)("$label rejects inherited input values", async (testCase) => {
    const input = Object.assign(Object.create({ role: "owner" }), testCase.input);
    const response = await testCase.action(input);
    expect(response).toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each(cases)("$label rejects symbol fields", async (testCase) => {
    const input = Object.assign({}, testCase.input, { [Symbol("actor")]: assigneeId });
    const response = await testCase.action(input);
    expect(response).toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each(cases)("$label rejects accessors without invoking them", async (testCase) => {
    const input = { ...testCase.input };
    const key = Object.keys(input)[0];
    const accessor = vi.fn(() => { throw new Error("SHOULD_NOT_RUN"); });
    Object.defineProperty(input, key, { enumerable: true, get: accessor });
    const response = await testCase.action(input);
    expect(response).toEqual(expect.objectContaining({ ok: false }));
    expect(accessor).not.toHaveBeenCalled();
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each(cases)("$label rejects a non-canonical operation UUID", async (testCase) => {
    const response = await testCase.action({
      ...testCase.input,
      operationId: operationId.toUpperCase(),
    });
    expect(response).toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it.each(cases)("$label rejects a malformed one-row command result", async (testCase) => {
    mocks.rpc.mockResolvedValue({
      data: [resultRow({ operation_id: operationId })],
      error: null,
    });
    const response = await testCase.action(testCase.input);
    expect(response).toEqual({
      ok: false,
      message: "The task changed, but its authoritative result was unavailable.",
      refreshRecommended: false,
    });
    expect(Object.keys(response)).not.toContain("operationId");
  });

  it("never returns Task, Membership, operation, timestamp, or evidence IDs", async () => {
    const response = await createTask(inputs.create);
    expect(Object.keys(response)).toEqual([
      "ok", "message", "replayed", "refreshRecommended",
    ]);
    expect(JSON.stringify(response)).not.toMatch(/2aaaaaaa|3bbbbbbb|4ccccccc|updated_at/);
  });

  it("requires exact one-row results", async () => {
    for (const data of [null, resultRow(), [], [resultRow(), resultRow()]]) {
      mocks.rpc.mockResolvedValueOnce({ data, error: null });
      await expect(startTask(inputs.lifecycle)).resolves.toEqual(expect.objectContaining({ ok: false }));
    }
  });

  it.each([
    ["TASK_NOT_FOUND", "22023", "The task is no longer available."],
    ["TASK_INVALID_INPUT", "22023", "Review the task details."],
    ["TASK_INVALID_TRANSITION", "55000", "The task can no longer make that transition."],
    ["TASK_TERMINAL", "55000", "This task is already completed or canceled."],
    ["TASK_ASSIGNEE_INVALID", "22023", "The selected assignee is not available."],
    ["TASK_RELATION_INVALID", "22023", "The selected related record is not available."],
    ["TASK_ATTENTION_NOT_AVAILABLE", "55000", "This attention item is no longer available."],
    ["TASK_ATTENTION_ALREADY_ACTIVE", "55000", "An active task already exists for this attention item."],
    ["TASK_SERVICE_OCCURRENCE_NOT_AVAILABLE", "22023", "This service occurrence is no longer available."],
    ["TASK_SERVICE_OCCURRENCE_NOT_OPEN", "55000", "Only an open service occurrence can be handed off."],
    ["TASK_SERVICE_OCCURRENCE_ALREADY_ACTIVE", "55000", "An active task already exists for this service occurrence."],
    ["TASK_SERVICE_OCCURRENCE_RELATION_IMMUTABLE", "55000", "A service occurrence task keeps its original relation."],
    ["TASK_OPERATION_CONFLICT", "55000", "This operation ID was already used for a different task request."],
    ["TASK_NO_CHANGE", "55000", "No task changes were detected."],
    ["TASK_CONCURRENT_STATE_CHANGE", "40001", "The task changed before this request completed. Refresh and try again."],
    ["NOT_AUTHORIZED", "42501", "You are not authorized to manage this task."],
  ])("maps exact %s without raw metadata", async (token, code, message) => {
    mocks.rpc.mockResolvedValue({
      data: null,
      error: { code, message: token, details: `receipt_id ${relationId}`, hint: "SQLSTATE" },
    });
    const response = await startTask(inputs.lifecycle);
    expect(response).toEqual({ ok: false, message, refreshRecommended: false });
    expect(JSON.stringify(response)).not.toMatch(/receipt_id|SQLSTATE|5ddddddd/);
  });

  it("rejects a known token paired with the wrong SQLSTATE", async () => {
    mocks.rpc.mockResolvedValue({
      data: null,
      error: { code: "XX000", message: "TASK_NOT_FOUND", detail: relationId },
    });
    await expect(startTask(inputs.lifecycle)).resolves.toEqual({
      ok: false,
      message: "The task could not be updated.",
      refreshRecommended: false,
    });
  });

  it("redacts unknown RPC and trusted-context errors", async () => {
    mocks.rpc.mockResolvedValue({
      data: null,
      error: { code: "XX000", message: `raw receipt ${relationId}` },
    });
    await expect(startTask(inputs.lifecycle)).resolves.toEqual({
      ok: false,
      message: "The task could not be updated.",
      refreshRecommended: false,
    });
    mocks.context.mockRejectedValue(new Error(`database SQLSTATE ${relationId}`));
    await expect(startTask(inputs.lifecycle)).resolves.toEqual({
      ok: false,
      message: "The task could not be updated.",
      refreshRecommended: false,
    });
  });

  it("rejects arrays, missing keys, wrong primitives, and non-enumerable values", async () => {
    await expect(startTask([])).resolves.toEqual(expect.objectContaining({ ok: false }));
    await expect(startTask({ taskId })).resolves.toEqual(expect.objectContaining({ ok: false }));
    await expect(startTask({ taskId, operationId: 1 })).resolves.toEqual(expect.objectContaining({ ok: false }));
    const input = { ...inputs.lifecycle };
    Object.defineProperty(input, "taskId", { enumerable: false, value: taskId });
    await expect(startTask(input)).resolves.toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("requires canonical Task UUIDs", async () => {
    await expect(startTask({ ...inputs.lifecycle, taskId: taskId.toUpperCase() }))
      .resolves.toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("requires explicit-offset due timestamps and permits explicit null clearing", async () => {
    await expect(updateTaskDueAt({ ...inputs.due, dueAt: "2090-01-01T00:00:00" }))
      .resolves.toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
    await expect(updateTaskDueAt({ ...inputs.due, dueAt: null }))
      .resolves.toEqual(expect.objectContaining({ ok: true }));
  });

  it("preserves exact details presence and clear semantics", async () => {
    await expect(updateTaskDetails(inputs.details)).resolves.toEqual(expect.objectContaining({ ok: true }));
    expect(mocks.rpc).toHaveBeenCalledWith("update_task_details", expect.objectContaining({
      p_update_title: false,
      p_title: null,
      p_update_description: true,
      p_description: null,
    }));
    mocks.rpc.mockClear();
    await expect(updateTaskDetails({
      ...inputs.details,
      updateDescription: false,
      description: null,
    })).resolves.toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("requires exact priority and paired relation values", async () => {
    await expect(updateTaskPriority({ ...inputs.priority, priority: "low" }))
      .resolves.toEqual(expect.objectContaining({ ok: false }));
    await expect(updateTaskRelation({ ...inputs.relation, relatedEntityId: null }))
      .resolves.toEqual(expect.objectContaining({ ok: false }));
    await expect(updateTaskRelation({
      ...inputs.relation,
      relatedEntityType: null,
      relatedEntityId: null,
    })).resolves.toEqual(expect.objectContaining({ ok: true }));
  });

  it("create-from-attention rejects browser subject, relation, condition, origin, role, and actor facts", async () => {
    for (const key of [
      "subjectId", "relatedEntityType", "conditionCode", "origin", "role", "actorMembershipId",
    ]) {
      mocks.rpc.mockClear();
      await expect(createTaskFromAttention({ ...inputs.attention, [key]: relationId }))
        .resolves.toEqual(expect.objectContaining({ ok: false }));
      expect(mocks.rpc).not.toHaveBeenCalled();
    }
  });

  it("create-from-occurrence accepts only deliberate Task fields and occurrence identity", async () => {
    for (const key of [
      "origin", "relatedEntityType", "relatedEntityId", "sourceAttentionKey",
      "clientId", "clientServiceId", "serviceObligationId", "role",
      "actorMembershipId", "organizationId",
    ]) {
      mocks.rpc.mockClear();
      await expect(createTaskFromServiceOccurrence({
        ...inputs.occurrence,
        [key]: relationId,
      })).resolves.toEqual(expect.objectContaining({ ok: false }));
      expect(mocks.rpc).not.toHaveBeenCalled();
    }
  });

  it("generic Task actions reject occurrence relations", async () => {
    await expect(createTask({
      ...inputs.create,
      relatedEntityType: "service_obligation_occurrence",
      relatedEntityId: occurrenceId,
    })).resolves.toEqual(expect.objectContaining({ ok: false }));
    await expect(updateTaskRelation({
      ...inputs.relation,
      relatedEntityType: "service_obligation_occurrence",
      relatedEntityId: occurrenceId,
    })).resolves.toEqual(expect.objectContaining({ ok: false }));
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("manual creation rejects browser-controlled origin and authority", async () => {
    for (const key of ["origin", "organizationId", "role", "actorMembershipId", "eventType"]) {
      mocks.rpc.mockClear();
      await expect(createTask({ ...inputs.create, [key]: "manual" }))
        .resolves.toEqual(expect.objectContaining({ ok: false }));
      expect(mocks.rpc).not.toHaveBeenCalled();
    }
  });
});
