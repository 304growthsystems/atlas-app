import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  loadTasks: vi.fn(),
  loadTaskAssignableMembersForCreation: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));
vi.mock("@/lib/task-read-model", () => ({
  loadTasks: mocks.loadTasks,
  loadTaskAssignableMembersForCreation: mocks.loadTaskAssignableMembersForCreation,
}));
vi.mock("@/components/tasks/create-task-form", () => ({
  CreateTaskForm: () => <div>Create Task Form</div>,
}));
vi.mock("@/components/tasks/task-list", () => ({
  TaskList: (props: { scope: string; tasks: unknown[] }) => (
    <div>
      Task List {props.scope} {props.tasks.length}
    </div>
  ),
}));

import TasksPage from "./page";

const taskRow = {
  taskId: "30000000-0000-4000-8000-000000000001",
  title: "Prepare proof",
  description: "Coordinate final approval.",
  status: "open",
  priority: "high",
  dueAt: "2090-01-01T00:00:00.000Z",
  isOverdue: false,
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

async function renderPage(search = {} as { scope?: string }) {
  const html = renderToStaticMarkup(
    await TasksPage({ searchParams: Promise.resolve(search) }),
  );
  return html;
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({
    supabase: {},
    membership: { role: "owner" },
  });
  mocks.loadCurrentManagedServiceContext.mockResolvedValue(null);
  mocks.loadTasks.mockResolvedValue([taskRow]);
  mocks.loadTaskAssignableMembersForCreation.mockResolvedValue([]);
});

describe("tasks page", () => {
  it("defaults to active scope and loads once", async () => {
    const html = await renderPage();

    expect(mocks.loadTasks).toHaveBeenCalledTimes(1);
    expect(mocks.loadTasks).toHaveBeenCalledWith("active");
    expect(mocks.loadTaskAssignableMembersForCreation).toHaveBeenCalledTimes(1);
    expect(html).toContain("Active Tasks");
    expect(html).toContain("Create Task Form");
  });

  it("denies managed client context before loading any Task data", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "Northstar Managed Services",
      clientName: "Juniper Family Dental",
      effectiveRole: "administrator",
      scopes: ["service_delivery"],
    });

    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadTasks).not.toHaveBeenCalled();
    expect(mocks.loadTaskAssignableMembersForCreation).not.toHaveBeenCalled();
  });

  it("supports completed scope", async () => {
    await renderPage({ scope: "completed" });
    expect(mocks.loadTasks).toHaveBeenCalledWith("completed");
  });

  it("supports canceled scope", async () => {
    await renderPage({ scope: "canceled" });
    expect(mocks.loadTasks).toHaveBeenCalledWith("canceled");
  });

  it("falls back to active scope for unknown values", async () => {
    await renderPage({ scope: "all" });
    expect(mocks.loadTasks).toHaveBeenCalledWith("active");
  });

  it.each([
    ["owner", "Organization Work Queue"],
    ["administrator", "Organization Work Queue"],
    ["sales_manager", "Authorized Work Queue"],
    ["finance", "Finance and Assigned Work"],
    ["designer", "Artwork and Production Work"],
    ["salesperson", "My Work"],
  ])("renders role-safe queue label for %s", async (role, label) => {
    mocks.getCurrentContext.mockResolvedValueOnce({ membership: { role } });
    const html = await renderPage();
    expect(html).toContain(label);
  });

  it("does not render create form for terminal scopes", async () => {
    const html = await renderPage({ scope: "completed" });
    expect(html).not.toContain("Create Task Form");
  });

  it("never discloses hidden totals", async () => {
    const html = await renderPage();
    expect(html).not.toContain("of ");
    expect(html).not.toContain("organization tasks");
  });
});
