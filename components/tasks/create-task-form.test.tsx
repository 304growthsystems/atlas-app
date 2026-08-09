// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createTask: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
  loadRelationOptions: vi.fn(),
}));

vi.mock("@/app/task-actions", () => ({
  createTask: mocks.createTask,
}));
vi.mock("@/app/task-read-actions", () => ({
  loadTaskRelationOptionsAction: mocks.loadRelationOptions,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { CreateTaskForm } from "@/components/tasks/create-task-form";

const operationId = "70000000-0000-4000-8000-000000000001";
const relationId = "30000000-0000-4000-8000-000000000001";

const members = [
  {
    membershipId: "20000000-0000-4000-8000-000000000001",
    displayName: "Atlas Owner",
    role: "owner" as const,
  },
];

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm() {
  return render(<CreateTaskForm assignableMembers={members} relationTypes={["campaign"]} />);
}

function submit() {
  fireEvent.submit(screen.getByRole("button", { name: /create task/i }).closest("form") as HTMLFormElement);
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUUID.mockReturnValue(operationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
  mocks.loadRelationOptions.mockResolvedValue({ ok: true, options: [] });
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("create task form", () => {
  it("does not generate operation id on invalid submission", async () => {
    renderForm();

    submit();
    await screen.findByText("Review the task details.");

    expect(mocks.randomUUID).not.toHaveBeenCalled();
    expect(mocks.createTask).not.toHaveBeenCalled();
  });

  it("submits the exact accepted createTask input shape", async () => {
    mocks.createTask.mockResolvedValue({
      ok: true,
      message: "Task created.",
      replayed: false,
      refreshRecommended: true,
    });

    renderForm();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: " Prepare proof " } });
    fireEvent.change(screen.getByLabelText("Description (optional)"), { target: { value: " Coordinate final review " } });
    fireEvent.change(screen.getByLabelText("Priority"), { target: { value: "high" } });
    fireEvent.change(screen.getByLabelText("Assignee (optional)"), {
      target: { value: members[0].membershipId },
    });

    submit();
    await screen.findByText("Task created.");

    expect(mocks.createTask).toHaveBeenCalledTimes(1);
    const payload = mocks.createTask.mock.calls[0][0];

    expect(Object.keys(payload).sort()).toEqual([
      "assigneeMembershipId",
      "description",
      "dueAt",
      "operationId",
      "priority",
      "relatedEntityId",
      "relatedEntityType",
      "title",
    ]);
    expect(payload).toEqual({
      operationId,
      title: "Prepare proof",
      description: "Coordinate final review",
      priority: "high",
      assigneeMembershipId: members[0].membershipId,
      dueAt: null,
      relatedEntityType: null,
      relatedEntityId: null,
    });

    expect(JSON.stringify(payload)).not.toContain("organization");
    expect(JSON.stringify(payload)).not.toContain("role");
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("loads one relation domain only after deliberate type selection and submits its option UUID", async () => {
    mocks.loadRelationOptions.mockResolvedValue({
      ok: true,
      options: [{
        relationType: "campaign",
        relationId,
        displayLabel: "Autumn Atlas",
        secondaryLabel: "North",
      }],
    });
    mocks.createTask.mockResolvedValue({
      ok: true,
      message: "Task created.",
      replayed: false,
      refreshRecommended: true,
    });

    const { container } = renderForm();
    expect(mocks.loadRelationOptions).not.toHaveBeenCalled();
    expect(container.innerHTML).not.toContain(relationId);

    fireEvent.change(screen.getByLabelText("Relation type"), { target: { value: "campaign" } });
    await screen.findByRole("option", { name: "Autumn Atlas — North" });
    expect(mocks.loadRelationOptions).toHaveBeenCalledTimes(1);
    expect(mocks.loadRelationOptions).toHaveBeenCalledWith({ relationType: "campaign" });

    fireEvent.change(screen.getByLabelText("Related record"), { target: { value: relationId } });
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Prepare proof" } });
    submit();
    await screen.findByText("Task created.");
    expect(mocks.createTask.mock.calls[0][0]).toMatchObject({
      relatedEntityType: "campaign",
      relatedEntityId: relationId,
    });
    expect(container.textContent).not.toContain(relationId);
    expect(container.querySelector('input[name*="relation" i]')).toBeNull();
  });

  it("reuses operation id across safe failure, malformed result, and thrown failure", async () => {
    mocks.createTask
      .mockResolvedValueOnce({ ok: false, message: "Review the task details.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "x", refreshRecommended: false, extra: "nope" })
      .mockRejectedValueOnce(new Error("secret"))
      .mockResolvedValueOnce({ ok: true, message: "Task created.", replayed: true, refreshRecommended: true });

    renderForm();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Prepare proof" } });

    submit();
    await screen.findByText("Review the task details.");
    submit();
    await screen.findByText("The task action result could not be verified.");
    submit();
    await screen.findByText("The task action result could not be verified.");
    submit();
    await screen.findByText("Task created.");

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    const ids = mocks.createTask.mock.calls.map((call) => call[0].operationId);
    expect(ids.every((id) => id === ids[0])).toBe(true);
  });

  it("prevents synchronous duplicate submissions", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.createTask.mockReturnValue(pending.promise);

    renderForm();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Prepare proof" } });

    await act(async () => {
      submit();
      submit();
    });

    expect(mocks.createTask).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Task created.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Task created.");
  });

  it("keeps terminal success if refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.createTask.mockResolvedValue({
      ok: true,
      message: "Task created.",
      replayed: false,
      refreshRecommended: true,
    });

    renderForm();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Prepare proof" } });
    submit();

    await screen.findByText("Task created.");
    expect((screen.getByRole("button", { name: /create task/i }) as HTMLButtonElement).disabled).toBe(true);
  });

  it("does not disclose operation ids in DOM", async () => {
    mocks.createTask.mockResolvedValue({
      ok: true,
      message: "Task created.",
      replayed: false,
      refreshRecommended: true,
    });

    const { container } = renderForm();
    fireEvent.change(screen.getByLabelText("Title"), { target: { value: "Prepare proof" } });
    submit();

    await screen.findByText("Task created.");
    expect(container.innerHTML).not.toContain(operationId);
    expect(container.querySelector('input[type="hidden"]')).toBeNull();
  });
});
