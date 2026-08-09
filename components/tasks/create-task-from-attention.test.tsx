// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createTaskFromAttention: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/task-actions", () => ({
  createTaskFromAttention: mocks.createTaskFromAttention,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { CreateTaskFromAttention } from "@/components/tasks/create-task-from-attention";

const attentionKey = `oa1_${"a".repeat(64)}`;
const operationId = "70000000-0000-4000-8000-000000000001";

const members = [
  {
    membershipId: "20000000-0000-4000-8000-000000000001",
    displayName: "Atlas Owner",
    role: "owner" as const,
  },
];

function renderForm() {
  return render(
    <CreateTaskFromAttention
      attentionKey={attentionKey}
      initialTitle="Payment coordination required"
      assignableMembers={members}
    />,
  );
}

function submit() {
  fireEvent.submit(
    screen.getByRole("button", { name: /create attention task/i }).closest("form") as HTMLFormElement,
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
  mocks.randomUUID.mockReturnValue(operationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("create task from attention", () => {
  it("does not auto-submit", () => {
    renderForm();
    expect(mocks.createTaskFromAttention).not.toHaveBeenCalled();
  });

  it("prefills title and does not visibly render attention key", () => {
    const { container } = renderForm();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));

    expect((screen.getByLabelText("Title") as HTMLInputElement).value).toBe("Payment coordination required");
    expect(container.textContent).not.toContain(attentionKey);
  });

  it("submits only accepted createTaskFromAttention input", async () => {
    mocks.createTaskFromAttention.mockResolvedValue({
      ok: true,
      message: "Task created from attention.",
      replayed: false,
      refreshRecommended: true,
    });

    renderForm();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));
    fireEvent.change(screen.getByLabelText("Description (optional)"), {
      target: { value: "Coordinate owner and finance handoff." },
    });
    fireEvent.change(screen.getByLabelText("Priority"), { target: { value: "high" } });

    submit();
    await screen.findByText("Task created from attention.");

    const payload = mocks.createTaskFromAttention.mock.calls[0][0];
    expect(Object.keys(payload).sort()).toEqual([
      "assigneeMembershipId",
      "attentionKey",
      "description",
      "dueAt",
      "operationId",
      "priority",
      "title",
    ]);

    expect(payload.attentionKey).toBe(attentionKey);
    expect(JSON.stringify(payload)).not.toContain("condition");
    expect(JSON.stringify(payload)).not.toContain("campaign");
    expect(JSON.stringify(payload)).not.toContain("subject");
    expect(JSON.stringify(payload)).not.toContain("relation");
  });

  it("shows duplicate-active message and reuses operation id", async () => {
    mocks.createTaskFromAttention
      .mockResolvedValueOnce({
        ok: false,
        message: "An active task already exists for this attention item.",
        refreshRecommended: false,
      })
      .mockResolvedValueOnce({
        ok: true,
        message: "Task created from attention.",
        replayed: true,
        refreshRecommended: true,
      });

    renderForm();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));

    submit();
    await screen.findByText("An active task already exists for this attention item.");
    submit();
    await screen.findByText("Task created from attention.");

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect(mocks.createTaskFromAttention.mock.calls[0][0].operationId)
      .toBe(mocks.createTaskFromAttention.mock.calls[1][0].operationId);
  });

  it("prevents synchronous duplicate submissions", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.createTaskFromAttention.mockReturnValue(pending.promise);

    renderForm();
    fireEvent.click(screen.getByRole("button", { name: "Create Task" }));

    await act(async () => {
      submit();
      submit();
    });

    expect(mocks.createTaskFromAttention).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Task created from attention.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Task created from attention.");
  });
});
