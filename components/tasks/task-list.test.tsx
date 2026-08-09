import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("@/components/tasks/task-actions", () => ({
  TaskActions: () => <div>Task Controls</div>,
}));
vi.mock("@/components/tasks/task-history", () => ({
  TaskHistory: () => <button type="button">View History</button>,
}));

import { TaskList } from "@/components/tasks/task-list";

const baseTask = {
  taskId: "30000000-0000-4000-8000-000000000001",
  title: "Prepare proof",
  description: "Coordinate final approval.",
  status: "open",
  priority: "urgent",
  dueAt: "2090-01-01T00:00:00.000Z",
  isOverdue: true,
  assigneeDisplayName: "Atlas Owner",
  hasAssignee: true,
  relatedEntityType: "campaign",
  relatedDisplayLabel: "Spring Mailer",
  origin: "manual",
  createdAt: "2026-08-08T00:00:00.000Z",
  updatedAt: "2026-08-08T00:00:00.000Z",
  completedAt: null,
  canceledAt: null,
  capabilities: {
    canStart: true,
    canReturnToOpen: false,
    canComplete: true,
    canCancel: true,
    canReassign: true,
    canEditDetails: true,
    canChangeDueAt: true,
    canChangePriority: true,
    canChangeRelation: true,
  },
} as const;

describe("task list", () => {
  it("renders safe task fields without internal identifiers", () => {
    const html = renderToStaticMarkup(
      <TaskList scope="active" tasks={[baseTask]} assignableMembers={[]} />,
    );

    expect(html).toContain("Prepare proof");
    expect(html).toContain("Coordinate final approval.");
    expect(html).toContain("open");
    expect(html).toContain("urgent");
    expect(html).toContain("Atlas Owner");
    expect(html).toContain("campaign: Spring Mailer");
    expect(html).toContain("overdue");
    expect(html).toContain("Task Controls");
    expect(html).toContain("View History");

    expect(html).not.toContain(baseTask.taskId);
    expect(html).not.toContain("membership");
    expect(html).not.toContain("organization_id");
    expect(html).not.toContain("operation_id");
    expect(html).not.toContain("attention_key");
  });

  it("shows terminal tasks as read only", () => {
    const completedTask = {
      ...baseTask,
      status: "completed",
      isOverdue: false,
      completedAt: "2026-08-09T00:00:00.000Z",
      dueAt: null,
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
    } as const;

    const html = renderToStaticMarkup(
      <TaskList scope="completed" tasks={[completedTask]} assignableMembers={[]} />,
    );

    expect(html).toContain("Completed");
    expect(html).not.toContain("Task Controls");
  });

  it.each([
    ["active", "No active tasks are currently visible to you."],
    ["completed", "No completed tasks are currently visible to you."],
    ["canceled", "No canceled tasks are currently visible to you."],
  ] as const)("renders safe empty state for %s", (scope, message) => {
    const html = renderToStaticMarkup(
      <TaskList scope={scope} tasks={[]} assignableMembers={[]} />,
    );
    expect(html).toContain(message);
  });
});
