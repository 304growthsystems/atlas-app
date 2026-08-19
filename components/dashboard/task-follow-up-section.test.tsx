import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import type { TaskOperationalFollowUp } from "@/lib/task-operational-follow-up";

vi.mock("./task-follow-up-card", () => ({
  TaskFollowUpCard: ({ row }: { row: TaskOperationalFollowUp }) => (
    <article>
      <p>{row.title}</p>
      {row.isOverdue ? <span>Overdue</span> : null}
      {row.assigneeInactive ? <span>Inactive assignee</span> : null}
      {row.priority === "urgent" ? <span>Urgent</span> : null}
    </article>
  ),
}));

import { TaskFollowUpSection } from "./task-follow-up-section";

const taskId1 = "30000000-0000-4000-8000-000000000001";
const taskId2 = "30000000-0000-4000-8000-000000000002";
const taskId3 = "30000000-0000-4000-8000-000000000003";
const taskId4 = "30000000-0000-4000-8000-000000000004";

function row(overrides: Partial<TaskOperationalFollowUp> = {}): TaskOperationalFollowUp {
  return {
    taskId: taskId1,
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
    relatedDisplayLabel: "Spring Campaign",
    origin: "manual",
    createdAt: "2026-08-08T00:00:00.000Z",
    capabilities: { canReassign: true, canComplete: true },
    ...overrides,
  };
}

function renderSection(rows: TaskOperationalFollowUp[], isTruncated = false) {
  return renderToStaticMarkup(
    <TaskFollowUpSection
      rows={rows}
      assignableMembers={[{ membershipId: "20000000-0000-4000-8000-000000000001", displayName: "Atlas Owner", role: "owner" }]}
      isTruncated={isTruncated}
    />,
  );
}

describe("task follow-up section", () => {
  beforeEach(() => vi.clearAllMocks());

  it("groups overdue, inactive, and urgent tasks once each", () => {
    const html = renderSection([
      row({ taskId: taskId1, title: "Overdue urgent", isOverdue: true, priority: "urgent" }),
      row({ taskId: taskId2, title: "Inactive overdue", isOverdue: true, assigneeInactive: true, assigneeDisplayName: "Former Member (inactive)", priority: "normal" }),
      row({ taskId: taskId3, title: "Inactive urgent", assigneeInactive: true, assigneeDisplayName: "Former Member (inactive)" }),
      row({ taskId: taskId4, title: "Urgent only", priority: "urgent", dueAt: "2090-01-02T00:00:00.000Z" }),
    ]);

    expect(html).toContain("Task Follow-Up");
    expect(html).toContain("Overdue Tasks");
    expect(html).toContain("Inactive Assignment");
    expect(html).toContain("Urgent Tasks");
    expect(html).toContain("Overdue urgent");
    expect(html).toContain("Inactive overdue");
    expect(html).toContain("Inactive urgent");
    expect(html).toContain("Urgent only");
    expect(html).not.toContain("Create Task");
    expect((html.match(/Overdue urgent/g) ?? []).length).toBe(1);
    expect((html.match(/Inactive overdue/g) ?? []).length).toBe(1);
    expect((html.match(/Inactive urgent/g) ?? []).length).toBe(1);
    expect((html.match(/Urgent only/g) ?? []).length).toBe(1);
  });

  it("shows a safe empty state", () => {
    const html = renderSection([]);
    expect(html).toContain("No Task follow-up items are visible for your role right now.");
    expect(html).not.toContain("Create Task");
  });

  it("shows a neutral truncation warning at the limit", () => {
    const html = renderSection(
      Array.from({ length: 100 }, (_, index) => row({
        taskId: `30000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
        title: `Task ${index + 1}`,
      })),
      true,
    );

    expect(html).toContain("Showing the first 100 Task follow-up items. Additional Tasks may require follow-up.");
    expect(html).toContain("100+");
  });
});
