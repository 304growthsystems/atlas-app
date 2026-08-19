import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadClient: vi.fn(),
  loadClientService: vi.fn(),
  loadServiceObligation: vi.fn(),
  loadServiceObligationOccurrences: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-access", () => ({ loadClient: mocks.loadClient }));
vi.mock("@/lib/client-services", () => ({ loadClientService: mocks.loadClientService }));
vi.mock("@/lib/service-obligations", () => ({
  loadServiceObligation: mocks.loadServiceObligation,
}));
vi.mock("@/lib/service-obligation-occurrences", () => ({
  loadServiceObligationOccurrences: mocks.loadServiceObligationOccurrences,
}));
vi.mock("@/components/tasks/create-task-from-service-occurrence", () => ({
  CreateTaskFromServiceOccurrence: ({ occurrenceId: id }: { occurrenceId: string }) => (
    <button data-occurrence-id={id}>Create Task</button>
  ),
}));
vi.mock("@/components/clients/service-obligation-controls", () => ({
  ServiceObligationControls: ({ obligation: value }: { obligation: typeof obligation }) => (
    value.canEdit || value.canActivate || value.canRetire
      ? <div>Obligation administration</div> : null
  ),
}));
vi.mock("@/components/clients/service-occurrence-controls", () => ({
  MaterializeServiceOccurrencesControl: ({ serviceObligationId: id }: { serviceObligationId: string }) => (
    <button data-obligation-id={id}>Materialize due occurrences</button>
  ),
  ServiceOccurrenceResolutionControls: ({ occurrenceId: id }: { occurrenceId: string }) => (
    <button data-resolution-occurrence-id={id}>Resolve occurrence</button>
  ),
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ServiceObligationDetailPage from "./page";

const clientId = "40000000-0000-4000-8000-000000000001";
const serviceId = "43000000-0000-4000-8000-000000000001";
const obligationId = "45000000-0000-4000-8000-000000000001";
const occurrenceId = "46000000-0000-4000-8000-000000000001";

const client = { clientId, name: "Smith Plumbing" };
const service = { clientServiceId: serviceId, serviceName: "Website Care" };
const obligation = {
  serviceObligationId: obligationId,
  code: "monthly_review",
  title: "Monthly Site Review",
  description: "Review the public site and record the outcome.",
  status: "active",
  scheduleType: "monthly",
  anchorOn: "2028-01-31",
  nextDueOn: "2028-02-29",
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canActivate: false,
  canRetire: true,
};
const occurrence = {
  serviceObligationOccurrenceId: occurrenceId,
  obligationCode: "monthly_review",
  obligationTitle: "Monthly Site Review",
  scheduledOn: "2099-01-31",
  status: "open",
  isOverdue: true,
  satisfiedAt: null,
  waivedAt: null,
  resolutionSummary: null,
  createdAt: "2028-01-01T00:00:00.000Z",
  canSatisfy: true,
  canWaive: true,
  hasActiveTaskHandoff: false,
  activeHandoffTaskId: null,
  activeHandoffTaskStatus: null,
  activeHandoffTaskTitle: null,
  activeHandoffAssigneeDisplayName: null,
};

async function renderPage(options: {
  clientId?: string;
  serviceId?: string;
  obligationId?: string;
  occurrences?: string;
} = {}) {
  return renderToStaticMarkup(await ServiceObligationDetailPage({
    params: Promise.resolve({
      clientId: options.clientId ?? clientId,
      clientServiceId: options.serviceId ?? serviceId,
      obligationId: options.obligationId ?? obligationId,
    }),
    searchParams: Promise.resolve({ occurrences: options.occurrences }),
  }));
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
  mocks.loadClient.mockResolvedValue(client);
  mocks.loadClientService.mockResolvedValue(service);
  mocks.loadServiceObligation.mockResolvedValue(obligation);
  mocks.loadServiceObligationOccurrences.mockResolvedValue([occurrence]);
});

describe("Service Obligation detail workspace", () => {
  it("performs exactly four parent-bound reads and renders safe breadcrumbs", async () => {
    const html = await renderPage();
    expect(mocks.loadClient).toHaveBeenCalledOnce();
    expect(mocks.loadClient).toHaveBeenCalledWith(clientId);
    expect(mocks.loadClientService).toHaveBeenCalledOnce();
    expect(mocks.loadClientService).toHaveBeenCalledWith(clientId, serviceId);
    expect(mocks.loadServiceObligation).toHaveBeenCalledOnce();
    expect(mocks.loadServiceObligation).toHaveBeenCalledWith(serviceId, obligationId);
    expect(mocks.loadServiceObligationOccurrences).toHaveBeenCalledOnce();
    expect(mocks.loadServiceObligationOccurrences).toHaveBeenCalledWith(obligationId, "open");
    for (const value of ["Clients", "Smith Plumbing", "Website Care", "Monthly Site Review", "Occurrences"]) {
      expect(html).toContain(value);
    }
  });

  it.each(["open", "satisfied", "waived"])(
    "loads only the selected %s Occurrence scope",
    async (scope) => {
      await renderPage({ occurrences: scope });
      expect(mocks.loadServiceObligationOccurrences).toHaveBeenCalledOnce();
      expect(mocks.loadServiceObligationOccurrences).toHaveBeenCalledWith(obligationId, scope);
    },
  );

  it("uses the authoritative overdue flag instead of recomputing the future date", async () => {
    const html = await renderPage();
    expect(html).toContain("Overdue");
    expect(html).toContain("2099");
  });

  it("renders returned terminal timestamps and resolution summaries", async () => {
    mocks.loadServiceObligationOccurrences.mockResolvedValue([{
      ...occurrence,
      status: "satisfied",
      isOverdue: false,
      satisfiedAt: "2028-02-01T15:30:00.000Z",
      resolutionSummary: "Reviewed and confirmed.",
      canSatisfy: false,
      canWaive: false,
    }]);
    const html = await renderPage({ occurrences: "satisfied" });
    expect(html).toContain("Reviewed and confirmed.");
    expect(html).not.toContain("Not resolved");
  });

  it("does not infer a hidden Salesperson resolution summary", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "salesperson" } });
    mocks.loadServiceObligationOccurrences.mockResolvedValue([{
      ...occurrence,
      status: "waived",
      isOverdue: false,
      waivedAt: "2028-02-01T15:30:00.000Z",
      resolutionSummary: null,
      canSatisfy: false,
      canWaive: false,
    }]);
    const html = await renderPage({ occurrences: "waived" });
    expect(html).toContain("Not recorded");
    expect(html.replace(/<[^>]+>/g, "")).not.toContain("hidden");
  });

  it.each([
    ["open", "No open occurrences are currently materialized."],
    ["satisfied", "No satisfied occurrences are recorded."],
    ["waived", "No waived occurrences are recorded."],
  ])("uses exact safe %s empty copy", async (scope, copy) => {
    mocks.loadServiceObligationOccurrences.mockResolvedValue([]);
    const html = await renderPage({ occurrences: scope });
    expect(html).toContain(copy);
    expect(html).not.toContain("All work is complete");
  });

  it.each(["finance", "designer"])(
    "denies %s before operational reads",
    async (role) => {
      mocks.getCurrentContext.mockResolvedValue({ membership: { role } });
      await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
      expect(mocks.loadClient).not.toHaveBeenCalled();
      expect(mocks.loadServiceObligationOccurrences).not.toHaveBeenCalled();
    },
  );

  it("rejects malformed UUID route params before operational reads", async () => {
    await expect(renderPage({ obligationId: "NOT-A-UUID" }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).not.toHaveBeenCalled();
    expect(mocks.loadServiceObligationOccurrences).not.toHaveBeenCalled();
  });

  it("coarsens an unauthorized exact Obligation after the same fixed composition", async () => {
    mocks.loadServiceObligation.mockResolvedValue(null);
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClient).toHaveBeenCalledOnce();
    expect(mocks.loadClientService).toHaveBeenCalledOnce();
    expect(mocks.loadServiceObligationOccurrences).toHaveBeenCalledOnce();
  });

  it("offers the dedicated handoff only for an open occurrence without an active Task", async () => {
    const html = await renderPage();
    expect(html).toContain("Create Task");
    expect(html).toContain(`data-occurrence-id=\"${occurrenceId}\"`);

    mocks.loadServiceObligationOccurrences.mockResolvedValue([{
      ...occurrence,
      hasActiveTaskHandoff: true,
      activeHandoffTaskId: "47000000-0000-4000-8000-000000000001",
      activeHandoffTaskStatus: "in_progress",
      activeHandoffTaskTitle: "Review customer website",
      activeHandoffAssigneeDisplayName: "Atlas Owner",
    }]);
    const activeHtml = await renderPage();
    expect(activeHtml).not.toContain("Create Task");
    expect(activeHtml).toContain("Review customer website");
    expect(activeHtml).toContain("in progress");
    expect(activeHtml).toContain("Atlas Owner");
    expect(activeHtml).toContain('href="/tasks"');
    expect(activeHtml).not.toContain("/tasks/47000000-0000-4000-8000-000000000001");
  });

  it("does not offer re-handoff for terminal occurrences or unauthorized roles", async () => {
    mocks.loadServiceObligationOccurrences.mockResolvedValue([{
      ...occurrence,
      status: "satisfied",
      isOverdue: false,
      satisfiedAt: "2028-02-01T15:30:00.000Z",
      resolutionSummary: "Done.",
      canSatisfy: false,
      canWaive: false,
    }]);
    expect(await renderPage({ occurrences: "satisfied" })).not.toContain("Create Task");

    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "sales_manager" } });
    mocks.loadServiceObligationOccurrences.mockResolvedValue([occurrence]);
    expect(await renderPage()).not.toContain("Create Task");
  });

  it("uses authoritative mutation capabilities and hides all controls from a Salesperson", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "salesperson" } });
    mocks.loadServiceObligation.mockResolvedValue({
      ...obligation,
      canEdit: false,
      canActivate: false,
      canRetire: false,
    });
    mocks.loadServiceObligationOccurrences.mockResolvedValue([{
      ...occurrence,
      canSatisfy: false,
      canWaive: false,
    }]);
    const html = await renderPage();
    expect(html).not.toContain("Obligation administration");
    expect(html).not.toContain("Materialize due occurrences");
    expect(html).not.toContain("Resolve occurrence");
    expect(html).not.toContain("Create Task");
  });

  it("shows an active Task independently on a terminal occurrence", async () => {
    mocks.loadServiceObligationOccurrences.mockResolvedValue([{
      ...occurrence,
      status: "waived",
      isOverdue: false,
      waivedAt: "2028-02-01T15:30:00.000Z",
      resolutionSummary: "No longer required.",
      canSatisfy: false,
      canWaive: false,
      hasActiveTaskHandoff: true,
      activeHandoffTaskId: "47000000-0000-4000-8000-000000000001",
      activeHandoffTaskStatus: "open",
      activeHandoffTaskTitle: "Follow up with customer",
      activeHandoffAssigneeDisplayName: null,
    }]);
    const html = await renderPage({ occurrences: "waived" });
    expect(html).toContain("Follow up with customer");
    expect(html).toContain("Assignee: Unassigned");
    expect(html).not.toContain("Create Task");
    expect(html).not.toContain("Resolve occurrence");
  });

  it("keeps the occurrence table responsive and labels its controls", async () => {
    const html = await renderPage();
    expect(html).toContain("overflow-hidden");
    expect(html).toContain("lg:table-row");
    expect(html).toContain("lg:hidden");
    expect(html).toContain('aria-labelledby="occurrences-heading"');
    expect(html).toContain('aria-label="Occurrence status"');
  });

  it("does not render internal parent or occurrence IDs as visible text", async () => {
    const html = await renderPage();
    const visibleText = html.replace(/<[^>]+>/g, "");
    for (const id of [clientId, serviceId, obligationId, occurrenceId]) {
      expect(visibleText).not.toContain(id);
    }
    for (const forbidden of [
      ">Materialize<", "Satisfy occurrence",
      "Waive occurrence", "<button",
    ]) {
      if (forbidden !== "<button") expect(html).not.toContain(forbidden);
    }
  });
});
