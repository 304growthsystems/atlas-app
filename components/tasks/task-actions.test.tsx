// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  startTask: vi.fn(),
  returnTaskToOpen: vi.fn(),
  completeTask: vi.fn(),
  cancelTask: vi.fn(),
  assignTask: vi.fn(),
  updateTaskDueAt: vi.fn(),
  updateTaskPriority: vi.fn(),
  updateTaskDetails: vi.fn(),
  updateTaskRelation: vi.fn(),
  loadRelationOptions: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/task-actions", () => ({
  startTask: mocks.startTask,
  returnTaskToOpen: mocks.returnTaskToOpen,
  completeTask: mocks.completeTask,
  cancelTask: mocks.cancelTask,
  assignTask: mocks.assignTask,
  updateTaskDueAt: mocks.updateTaskDueAt,
  updateTaskPriority: mocks.updateTaskPriority,
  updateTaskDetails: mocks.updateTaskDetails,
  updateTaskRelation: mocks.updateTaskRelation,
}));
vi.mock("@/app/task-read-actions", () => ({
  loadTaskRelationOptionsAction: mocks.loadRelationOptions,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { TaskActions } from "@/components/tasks/task-actions";

const task = {
  taskId: "30000000-0000-4000-8000-000000000001",
  title: "Prepare proof",
  description: "Coordinate final approval.",
  status: "open" as const,
  priority: "normal" as const,
  dueAt: "2090-01-01T00:00:00.000Z",
  isOverdue: false,
  assigneeDisplayName: "Atlas Owner",
  hasAssignee: true,
  relatedEntityType: "campaign" as const,
  relatedDisplayLabel: "Spring Mailer",
  origin: "manual" as const,
  createdAt: "2026-08-08T00:00:00.000Z",
  updatedAt: "2026-08-08T00:00:00.000Z",
  completedAt: null,
  canceledAt: null,
  capabilities: {
    canStart: true,
    canReturnToOpen: true,
    canComplete: true,
    canCancel: true,
    canReassign: true,
    canEditDetails: true,
    canChangeDueAt: true,
    canChangePriority: true,
    canChangeRelation: true,
  },
};

const members = [
  {
    membershipId: "20000000-0000-4000-8000-000000000001",
    displayName: "Atlas Owner",
    role: "owner" as const,
  },
];

const success = {
  ok: true,
  message: "Task updated.",
  replayed: false,
  refreshRecommended: true,
} as const;
const relationId = "40000000-0000-4000-8000-000000000001";

function renderActions() {
  return render(<TaskActions task={task} assignableMembers={members} relationTypes={["campaign"]} />);
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUUID
    .mockReturnValueOnce("70000000-0000-4000-8000-000000000001")
    .mockReturnValueOnce("70000000-0000-4000-8000-000000000002")
    .mockReturnValue("70000000-0000-4000-8000-000000000003");
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);

  mocks.startTask.mockResolvedValue(success);
  mocks.returnTaskToOpen.mockResolvedValue(success);
  mocks.completeTask.mockResolvedValue(success);
  mocks.cancelTask.mockResolvedValue(success);
  mocks.assignTask.mockResolvedValue(success);
  mocks.updateTaskDueAt.mockResolvedValue(success);
  mocks.updateTaskPriority.mockResolvedValue(success);
  mocks.updateTaskDetails.mockResolvedValue(success);
  mocks.updateTaskRelation.mockResolvedValue(success);
  mocks.loadRelationOptions.mockResolvedValue({ ok: true, options: [] });
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("task actions", () => {
  it("calls lifecycle actions with task id and one operation id", async () => {
    renderActions();

    fireEvent.click(screen.getByRole("button", { name: "Start" }));
    await screen.findByText("Task updated.");

    expect(mocks.startTask).toHaveBeenCalledTimes(1);
    expect(Object.keys(mocks.startTask.mock.calls[0][0]).sort()).toEqual(["operationId", "taskId"]);
    expect(mocks.startTask.mock.calls[0][0].taskId).toBe(task.taskId);

    fireEvent.click(screen.getByRole("button", { name: "Return to Open" }));
    await screen.findByText("Task updated.");
    expect(mocks.returnTaskToOpen).toHaveBeenCalledTimes(1);

    fireEvent.click(screen.getByRole("button", { name: "Complete" }));
    await screen.findByText("Task updated.");
    expect(mocks.completeTask).toHaveBeenCalledTimes(1);

    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await screen.findByText("Task updated.");
    expect(mocks.cancelTask).toHaveBeenCalledTimes(1);
  });

  it("prevents synchronous duplicate lifecycle submissions", async () => {
    const pending = deferred<typeof success>();
    mocks.startTask.mockReturnValue(pending.promise);

    renderActions();

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Start" }));
      fireEvent.click(screen.getByRole("button", { name: "Start" }));
    });

    expect(mocks.startTask).toHaveBeenCalledTimes(1);
    pending.resolve(success);
    await screen.findByText("Task updated.");
  });

  it("supports replay success and refresh fallback", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.completeTask.mockResolvedValue({ ...success, replayed: true });

    renderActions();
    fireEvent.click(screen.getByRole("button", { name: "Complete" }));

    await screen.findByText("Task updated.");
    expect(mocks.completeTask).toHaveBeenCalledTimes(1);
  });

  it("updates assignment using safe member projection only", async () => {
    renderActions();

    fireEvent.change(screen.getByRole("combobox", { name: "Assignment" }), {
      target: { value: members[0].membershipId },
    });
    fireEvent.click(screen.getByRole("button", { name: "Update assignment" }));

    await screen.findByText("Task updated.");
    const payload = mocks.assignTask.mock.calls[0][0];
    expect(payload.assigneeMembershipId).toBe(members[0].membershipId);

    fireEvent.change(screen.getByRole("combobox", { name: "Assignment" }), {
      target: { value: "" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Update assignment" }));
    await screen.findByText("Task updated.");
    expect(mocks.assignTask.mock.calls[1][0].assigneeMembershipId).toBeNull();
  });

  it("converts due date local input to explicit ISO and supports clear null", async () => {
    renderActions();

    fireEvent.change(screen.getByLabelText("Due date/time"), {
      target: { value: "2026-08-08T10:30" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Save due date" }));
    await screen.findByText("Task updated.");

    expect(mocks.updateTaskDueAt.mock.calls[0][0].dueAt).toMatch(/^2026-08-08T/);
    expect(mocks.updateTaskDueAt.mock.calls[0][0].dueAt.endsWith("Z")).toBe(true);

    fireEvent.click(screen.getByRole("button", { name: "Clear due date" }));
    await screen.findByText("Task updated.");
    expect(mocks.updateTaskDueAt.mock.calls[1][0].dueAt).toBeNull();
  });

  it("submits exact priority values only", async () => {
    renderActions();

    fireEvent.change(screen.getByLabelText("Priority"), { target: { value: "urgent" } });
    fireEvent.click(screen.getByRole("button", { name: "Save priority" }));

    await screen.findByText("Task updated.");
    expect(mocks.updateTaskPriority.mock.calls[0][0].priority).toBe("urgent");
  });

  it("updates details with explicit field-presence semantics", async () => {
    renderActions();

    fireEvent.change(screen.getByLabelText("Task title"), { target: { value: "Prepare final proof" } });
    fireEvent.change(screen.getByLabelText("Task description"), { target: { value: "" } });
    fireEvent.click(screen.getByRole("button", { name: "Save details" }));

    await screen.findByText("Task updated.");

    expect(mocks.updateTaskDetails).toHaveBeenCalledTimes(1);
    expect(mocks.updateTaskDetails.mock.calls[0][0]).toMatchObject({
      updateTitle: true,
      title: "Prepare final proof",
      updateDescription: true,
      description: null,
    });
  });

  it("edits and clears relations only through lazily loaded safe options", async () => {
    mocks.loadRelationOptions.mockResolvedValue({
      ok: true,
      options: [{ relationType: "campaign", relationId, displayLabel: "Winter Atlas", secondaryLabel: null }],
    });
    const { container } = renderActions();
    expect(screen.getByText("Current: Campaign: Spring Mailer")).toBeTruthy();
    expect(mocks.loadRelationOptions).not.toHaveBeenCalled();

    fireEvent.change(screen.getByLabelText("New relation type"), { target: { value: "campaign" } });
    await screen.findByRole("option", { name: "Winter Atlas" });
    fireEvent.change(screen.getByLabelText("New related record"), { target: { value: relationId } });
    fireEvent.click(screen.getByRole("button", { name: "Update related record" }));
    await screen.findByText("Task updated.");
    expect(mocks.updateTaskRelation.mock.calls[0][0]).toMatchObject({
      relatedEntityType: "campaign",
      relatedEntityId: relationId,
    });

    fireEvent.click(screen.getByRole("button", { name: "Clear related record" }));
    await screen.findByText("Task updated.");
    expect(mocks.updateTaskRelation.mock.calls[1][0]).toMatchObject({
      relatedEntityType: null,
      relatedEntityId: null,
    });
    expect(container.textContent).not.toContain(relationId);
    expect(container.querySelector('input[type="text"][name*="relation" i]')).toBeNull();
  });

  it("hides controls when capability booleans are false", () => {
    render(
      <TaskActions
        task={{
          ...task,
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
        }}
        assignableMembers={members}
      />,
    );

    expect(screen.queryByRole("button", { name: "Start" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Update assignment" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Save due date" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Save priority" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Save details" })).toBeNull();
  });
});
