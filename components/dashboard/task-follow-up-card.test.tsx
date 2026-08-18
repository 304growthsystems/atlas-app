// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  assignTask: vi.fn(),
  completeTask: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));
vi.mock("@/app/task-actions", () => ({
  assignTask: mocks.assignTask,
  completeTask: mocks.completeTask,
}));

import { TaskFollowUpCard } from "./task-follow-up-card";

const taskId = "30000000-0000-4000-8000-000000000001";
const memberId = "20000000-0000-4000-8000-000000000001";

function row(overrides: Record<string, unknown> = {}) {
  return {
    taskId,
    title: "Escalate campaign proof",
    status: "open" as const,
    priority: "urgent" as const,
    dueAt: "2090-01-01T00:00:00.000Z",
    isOverdue: false,
    assigneeInactive: false,
    assigneeDisplayName: "Atlas Owner",
    relatedEntityType: "campaign" as const,
    relatedDisplayLabel: "Spring Campaign",
    origin: "manual" as const,
    createdAt: "2026-08-08T00:00:00.000Z",
    capabilities: { canReassign: true, canComplete: true },
    ...overrides,
  };
}

function renderCard(
  overrides: Record<string, unknown> = {},
  assignableMembers = [{ membershipId: memberId, displayName: "Atlas Owner", role: "owner" as const }],
) {
  return render(
    <TaskFollowUpCard
      row={row(overrides) as never}
      assignableMembers={assignableMembers}
    />,
  );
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

  mocks.completeTask.mockResolvedValue({
    ok: true,
    message: "Task updated.",
    replayed: false,
    refreshRecommended: true,
  });
  mocks.assignTask.mockResolvedValue({
    ok: true,
    message: "Task updated.",
    replayed: false,
    refreshRecommended: true,
  });
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("task follow-up card", () => {
  it("renders safe status, overdue, urgent, and inactive-assignee text without ids", () => {
    const { container } = renderCard({
      isOverdue: true,
      assigneeInactive: true,
      assigneeDisplayName: "Former Member (inactive)",
    });

    expect(screen.getByText("Overdue")).toBeTruthy();
    expect(screen.getByText("Urgent")).toBeTruthy();
    expect(screen.getByText("Inactive assignee")).toBeTruthy();
    expect(screen.getByText("Assigned member is inactive and this task needs reassigned.")).toBeTruthy();
    expect(container.textContent).not.toContain(taskId);
    expect(container.textContent).not.toContain(memberId);
  });

  it("completes with the accepted task action and reuses one operation id", async () => {
    renderCard();

    fireEvent.click(screen.getByRole("button", { name: "Complete" }));
    await screen.findByText("Task updated.");

    expect(mocks.completeTask).toHaveBeenCalledTimes(1);
    expect(Object.keys(mocks.completeTask.mock.calls[0][0]).sort()).toEqual(["operationId", "taskId"]);
    expect(mocks.completeTask.mock.calls[0][0].taskId).toBe(taskId);

    mocks.completeTask.mockResolvedValueOnce({
      ok: true,
      message: "Task updated.",
      replayed: true,
      refreshRecommended: true,
    });

    fireEvent.click(screen.getByRole("button", { name: "Complete" }));
    await screen.findByText("Task updated.");
    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
  });

  it("reassigns through bounded options only", async () => {
    renderCard();

    fireEvent.change(screen.getByRole("combobox"), { target: { value: memberId } });
    fireEvent.click(screen.getByRole("button", { name: "Update assignment" }));

    await screen.findByText("Task updated.");

    const payload = mocks.assignTask.mock.calls[0][0];
    expect(payload.assigneeMembershipId).toBe(memberId);
    expect(payload.taskId).toBe(taskId);
  });

  it("prevents inline reassignment controls when the capability is absent", () => {
    renderCard({ capabilities: { canReassign: false, canComplete: true } });
    expect(screen.queryByRole("combobox")).toBeNull();
    expect(screen.getByText("Next action: Complete this Task")).not.toBeNull();
  });

  it("explains the blocker when the current role has no valid task action", () => {
    renderCard({ capabilities: { canReassign: false, canComplete: false } });

    expect(screen.getByText("Next action: Coordinate with an authorized operator")).not.toBeNull();
    expect(screen.getByText("Blocked here: your role cannot update this Task.")).not.toBeNull();
    expect(screen.queryByRole("button", { name: "Complete" })).toBeNull();
    expect(screen.queryByRole("combobox")).toBeNull();
  });

  it("explains reassignment is blocked when no active assignee exists", () => {
    renderCard({ capabilities: { canReassign: true, canComplete: false } }, []);

    expect(screen.getByText("Next action: Reassign this Task")).not.toBeNull();
    expect(screen.getByText("Blocked here: no active assignee is available.")).not.toBeNull();
    expect(screen.queryByRole("combobox")).toBeNull();
  });

  it("keeps terminal success even if refresh fails", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.completeTask.mockResolvedValueOnce({
      ok: true,
      message: "Task updated.",
      replayed: false,
      refreshRecommended: true,
    });

    renderCard();
    fireEvent.click(screen.getByRole("button", { name: "Complete" }));

    await screen.findByText("Task updated.");
  });

  it("prevents synchronous duplicate submissions", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.completeTask.mockReturnValue(pending.promise);

    renderCard();

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Complete" }));
      fireEvent.click(screen.getByRole("button", { name: "Complete" }));
    });

    expect(mocks.completeTask).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Task updated.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Task updated.");
  });
});
