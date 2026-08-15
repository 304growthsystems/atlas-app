// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(),
  loadAssignees: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/task-actions", () => ({
  createTaskFromServiceOccurrence: mocks.create,
}));
vi.mock("@/app/task-read-actions", () => ({
  loadServiceOccurrenceTaskAssigneesAction: mocks.loadAssignees,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { CreateTaskFromServiceOccurrence } from "./create-task-from-service-occurrence";

const occurrenceId = "40000000-0000-4000-8000-000000000001";
const operationId = "50000000-0000-4000-8000-000000000001";
const assignee = {
  membershipId: "20000000-0000-4000-8000-000000000001",
  displayName: "Atlas Owner",
  role: "owner" as const,
};

function renderControl() {
  return render(
    <CreateTaskFromServiceOccurrence
      occurrenceId={occurrenceId}
      initialTitle="Monthly Site Review — Jan 31, 2099"
    />,
  );
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUUID.mockReturnValue(operationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
  mocks.loadAssignees.mockResolvedValue({ ok: true, assignees: [assignee] });
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("service occurrence Task handoff", () => {
  it("uses unique form IDs and exposes its expanded state when repeated", async () => {
    render(
      <>
        <CreateTaskFromServiceOccurrence occurrenceId={occurrenceId} initialTitle="First task" />
        <CreateTaskFromServiceOccurrence occurrenceId={occurrenceId} initialTitle="Second task" />
      </>,
    );
    const toggles = screen.getAllByRole("button", { name: "Create Task" });
    expect(toggles).toHaveLength(2);
    expect(toggles[0].getAttribute("aria-controls"))
      .not.toBe(toggles[1].getAttribute("aria-controls"));

    fireEvent.click(toggles[0]);
    fireEvent.click(toggles[1]);
    await screen.findAllByRole("button", { name: "Create occurrence task" });

    const ids = [...document.querySelectorAll("[id]")].map((element) => element.id);
    expect(new Set(ids).size).toBe(ids.length);
    expect(toggles.every((toggle) => toggle.getAttribute("aria-expanded") === "true"))
      .toBe(true);
  });

  it("loads only bounded assignee options when deliberately opened", async () => {
    renderControl();
    expect(mocks.loadAssignees).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));
    await screen.findByRole("option", { name: "Atlas Owner (owner)" });
    expect(mocks.loadAssignees).toHaveBeenCalledWith({ occurrenceId });
    expect(mocks.loadAssignees).toHaveBeenCalledOnce();
  });

  it("submits only the dedicated occurrence command payload", async () => {
    mocks.create.mockResolvedValue({
      ok: true,
      message: "Task created from service occurrence.",
      replayed: false,
      refreshRecommended: true,
    });
    const { container } = renderControl();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));
    await screen.findByRole("option", { name: "Atlas Owner (owner)" });
    fireEvent.change(screen.getByLabelText("Assignee (optional)"), {
      target: { value: assignee.membershipId },
    });
    fireEvent.submit(container.querySelector("form") as HTMLFormElement);
    await screen.findByText("Task created from service occurrence.");
    expect(mocks.create).toHaveBeenCalledWith({
      operationId,
      occurrenceId,
      title: "Monthly Site Review — Jan 31, 2099",
      description: null,
      priority: "normal",
      assigneeMembershipId: assignee.membershipId,
      dueAt: null,
    });
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });

  it("prevents synchronous duplicate submissions", async () => {
    let resolve!: (value: unknown) => void;
    mocks.create.mockReturnValue(new Promise((done) => { resolve = done; }));
    const { container } = renderControl();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));
    await screen.findByRole("option", { name: "Atlas Owner (owner)" });
    await act(async () => {
      fireEvent.submit(container.querySelector("form") as HTMLFormElement);
      fireEvent.submit(container.querySelector("form") as HTMLFormElement);
    });
    expect(mocks.create).toHaveBeenCalledOnce();
    resolve({ ok: true, message: "Task created.", replayed: false, refreshRecommended: true });
    await screen.findByText("Task created.");
  });

  it("reuses the operation ID when an active-handoff race is retried", async () => {
    mocks.create
      .mockResolvedValueOnce({
        ok: false,
        message: "An active task already exists for this service occurrence.",
        refreshRecommended: false,
      })
      .mockResolvedValueOnce({
        ok: true,
        message: "Task created from service occurrence.",
        replayed: true,
        refreshRecommended: true,
      });
    const { container } = renderControl();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));
    await screen.findByRole("option", { name: "Atlas Owner (owner)" });
    const form = container.querySelector("form") as HTMLFormElement;
    fireEvent.submit(form);
    await screen.findByText("An active task already exists for this service occurrence.");
    fireEvent.submit(form);
    await screen.findByText("Task created from service occurrence.");
    expect(mocks.create.mock.calls[0][0].operationId)
      .toBe(mocks.create.mock.calls[1][0].operationId);
    expect(mocks.randomUUID).toHaveBeenCalledOnce();
  });
});
