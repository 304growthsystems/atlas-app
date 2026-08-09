// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ history: vi.fn() }));
vi.mock("@/app/task-read-actions", () => ({ loadTaskHistoryAction: mocks.history }));

import { TaskHistory } from "@/components/tasks/task-history";

const taskId = "30000000-0000-4000-8000-000000000001";
const event = {
  eventType: "priority_changed" as const,
  actorDisplayName: "Atlas Owner",
  occurredAt: "2026-08-08T12:00:00.000Z",
  summaryText: "Task priority updated.",
  fieldName: "priority" as const,
  previousDisplayValue: "Normal",
  newDisplayValue: "High",
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.history.mockResolvedValue({ ok: true, events: [event] });
});

afterEach(cleanup);

describe("Task history", () => {
  it("does not preload and loads only when deliberately opened", async () => {
    render(<TaskHistory taskId={taskId} />);
    expect(mocks.history).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "View History" }));
    await screen.findByText("Task priority updated.");
    expect(mocks.history).toHaveBeenCalledTimes(1);
    expect(mocks.history).toHaveBeenCalledWith({ taskId });
  });

  it("renders normalized values without the internal Task ID", async () => {
    const { container } = render(<TaskHistory taskId={taskId} />);
    fireEvent.click(screen.getByRole("button", { name: "View History" }));
    await screen.findByText("Normal → High");
    expect(container.textContent).toContain("Atlas Owner");
    expect(container.innerHTML).not.toContain(taskId);
    expect(container.textContent).not.toContain("previous_values");
  });

  it("shows a safe failure state", async () => {
    mocks.history.mockResolvedValue({ ok: false, message: "Task history could not be loaded." });
    render(<TaskHistory taskId={taskId} />);
    fireEvent.click(screen.getByRole("button", { name: "View History" }));
    expect((await screen.findByRole("alert")).textContent).toBe("Task history could not be loaded.");
  });

  it("shows only the inexact truncation notice at the fixed limit", async () => {
    mocks.history.mockResolvedValue({
      ok: true,
      events: Array.from({ length: 100 }, (_, index) => ({
        ...event,
        occurredAt: new Date(Date.UTC(2026, 7, 8, 12, 0, 0) - index * 1000).toISOString(),
      })),
    });
    render(<TaskHistory taskId={taskId} />);
    fireEvent.click(screen.getByRole("button", { name: "View History" }));
    await screen.findByText("Additional task history may exist.");
    expect(screen.queryByText(/total/i)).toBeNull();
  });

  it("does not refetch when reopened after success", async () => {
    render(<TaskHistory taskId={taskId} />);
    fireEvent.click(screen.getByRole("button", { name: "View History" }));
    await screen.findByText("Task priority updated.");
    fireEvent.click(screen.getByRole("button", { name: "Hide History" }));
    fireEvent.click(screen.getByRole("button", { name: "View History" }));
    expect(mocks.history).toHaveBeenCalledTimes(1);
  });
});
