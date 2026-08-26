import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import type { OperationalAttention } from "@/lib/operational-attention";
import type { OperationalSummary } from "@/lib/operational-summary";
import type { ServiceOperationalAttention } from "@/lib/service-operational-attention";
import type { TaskOperationalFollowUp } from "@/lib/task-operational-follow-up";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadOperationalAttention: vi.fn(),
  loadServiceOperationalAttention: vi.fn(),
  loadClientRequestAttention: vi.fn(),
  loadOperationalSummary: vi.fn(),
  loadTaskOperationalFollowUp: vi.fn(),
  loadTaskAssignableMembersForCreation: vi.fn(),
  loadCommandCenterEvaluation: vi.fn(),
  loadFirstUseReadiness: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  loadWorkspaceModuleAccess: vi.fn(),
  loadGeneralSalesOpportunities: vi.fn(),
  loadWonSaleOnboardingPortfolio: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({
  getCurrentContext: mocks.getCurrentContext,
}));
vi.mock("@/lib/operational-attention", () => ({
  loadOperationalAttention: mocks.loadOperationalAttention,
}));
vi.mock("@/lib/service-operational-attention", () => ({
  loadServiceOperationalAttention: mocks.loadServiceOperationalAttention,
}));
vi.mock("@/lib/operational-summary", () => ({
  loadOperationalSummary: mocks.loadOperationalSummary,
}));
vi.mock("@/lib/task-operational-follow-up", () => ({
  loadTaskOperationalFollowUp: mocks.loadTaskOperationalFollowUp,
}));
vi.mock("@/lib/task-read-model", () => ({
  loadTaskAssignableMembersForCreation: mocks.loadTaskAssignableMembersForCreation,
}));
vi.mock("@/lib/command-center-evaluation", () => ({
  loadCommandCenterEvaluation: mocks.loadCommandCenterEvaluation,
}));
vi.mock("@/lib/first-use-readiness", () => ({
  loadFirstUseReadiness: mocks.loadFirstUseReadiness,
}));
vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("@/lib/client-requests", () => ({
  loadClientRequestAttention: mocks.loadClientRequestAttention,
  clientRequestAttentionEvaluation: (rows: unknown[]) => ({
    evaluatedRequestCount: rows.length,
    isTruncated: false,
    evaluationComplete: true,
  }),
}));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("@/lib/general-sales-opportunities", () => ({
  loadGeneralSalesOpportunities: mocks.loadGeneralSalesOpportunities,
}));
vi.mock("@/lib/won-sale-onboarding-portfolio", () => ({
  loadWonSaleOnboardingPortfolio: mocks.loadWonSaleOnboardingPortfolio,
}));
vi.mock("@/components/tasks/create-task-from-attention", () => ({
  CreateTaskFromAttention: () => <span>Create Task</span>,
}));
vi.mock("@/components/dashboard/task-follow-up-section", () => ({
  TaskFollowUpSection: ({ rows, isTruncated }: { rows: TaskOperationalFollowUp[]; isTruncated: boolean }) => (
    <section>
      <h2>Task Follow-Up</h2>
      <p>{rows.map((row) => row.title).join(" ")}</p>
      {isTruncated ? <p>100+</p> : null}
    </section>
  ),
}));

import Dashboard from "./page";

const organizationId = "00000000-0000-4000-8000-000000000001";
const campaignA = "00000000-0000-4000-8000-000000000111";
const campaignB = "00000000-0000-4000-8000-000000000112";
const clientId = "20000000-0000-4000-8000-000000000001";
const clientServiceId = "30000000-0000-4000-8000-000000000001";
const obligationId = "40000000-0000-4000-8000-000000000001";

function attention(
  overrides: Partial<OperationalAttention> = {},
): OperationalAttention {
  return {
    attentionKey: `oa1_${"a".repeat(64)}`,
    correlationKey: `cc1_${"a".repeat(64)}`,
    navigationKey: `ccn1_${"a".repeat(64)}`,
    urgencyWindow: "immediate",
    conditionCode: "campaign_release_required",
    kind: "production",
    severity: "action_required",
    queueScope: "organization",
    subject: {
      type: "campaign",
      id: campaignA,
      campaignId: campaignA,
    },
    display: {
      title: "Campaign release required",
      detail: "Review final production blockers before release.",
    },
    deadline: {
      dueOn: null,
      dueAt: null,
      daysUntilDue: null,
    },
    actionCode: "campaign_release",
    canAct: true,
    activeTaskHandoff: null,
    ...overrides,
  };
}

function summary(
  overrides: Partial<OperationalSummary> = {},
): OperationalSummary {
  return {
    summaryCode: "active_campaigns",
    kind: "general",
    displayLabel: "Active campaigns",
    count: "4",
    countNumber: 4,
    ...overrides,
  };
}

function serviceAttention(
  overrides: Partial<ServiceOperationalAttention> = {},
): ServiceOperationalAttention {
  return {
    attentionKey: `soa1_${"a".repeat(64)}`,
    correlationKey: `cc1_${"b".repeat(64)}`,
    urgencyWindow: "immediate",
    conditionCode: "service_occurrence_overdue",
    severity: "action_required",
    queueScope: "organization",
    subject: {
      type: "service_obligation_occurrence",
      id: "50000000-0000-4000-8000-000000000001",
    },
    navigation: { clientId, clientServiceId, serviceObligationId: obligationId },
    display: {
      title: "Monthly Website Review is overdue",
      detail: "Atlas Client · Website Care · scheduled 2026-08-12",
    },
    scheduledOn: "2026-08-12",
    daysRelative: -2,
    activeTaskHandoff: null,
    actionCode: "service_obligation_review",
    canAct: true,
    ...overrides,
  };
}

function followUp(overrides: Partial<TaskOperationalFollowUp> = {}): TaskOperationalFollowUp {
  return {
    taskId: "30000000-0000-4000-8000-000000000001",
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

function createSupabaseCampaignLookup(rows: Array<{ id: string; name: string }>) {
  const inQuery = vi.fn(async (_column: string, ids: string[]) => ({
    data: rows.filter((row) => ids.includes(row.id)),
    error: null,
  }));
  const eqQuery = vi.fn(() => ({ in: inQuery }));
  const selectQuery = vi.fn(() => ({ eq: eqQuery }));
  const fromQuery = vi.fn(() => ({ select: selectQuery }));

  return {
    client: { from: fromQuery },
    fromQuery,
    selectQuery,
    eqQuery,
    inQuery,
  };
}

async function renderPage() {
  return renderToStaticMarkup(await Dashboard());
}

beforeEach(() => {
  vi.clearAllMocks();

  const lookup = createSupabaseCampaignLookup([
    { id: campaignA, name: "Atlas Spring Mailer" },
    { id: campaignB, name: "Atlas Summer Mailer" },
  ]);

  mocks.getCurrentContext.mockResolvedValue({
    organizationId,
    membership: {
      id: "00000000-0000-4000-8000-000000000010",
      role: "owner",
      status: "active",
    },
    supabase: lookup.client,
  });

  mocks.loadOperationalAttention.mockResolvedValue([
    attention({
      attentionKey: `oa1_${"1".repeat(64)}`,
      severity: "critical",
      display: {
        title: "Critical inventory conflict",
        detail: "Inventory integrity requires immediate review.",
      },
      deadline: {
        dueOn: "2026-08-08",
        dueAt: null,
        daysUntilDue: -1,
      },
      actionCode: "campaign_fill_inventory",
    }),
    attention({
      attentionKey: `oa1_${"2".repeat(64)}`,
      display: {
        title: "Placement confirmation required",
        detail: "This reservation is ready for controlled confirmation.",
      },
      deadline: {
        dueOn: "2026-08-08",
        dueAt: null,
        daysUntilDue: 0,
      },
      actionCode: "placement_confirm",
      subject: {
        type: "placement",
        id: "00000000-0000-4000-8000-000000000211",
        campaignId: campaignA,
      },
    }),
    attention({
      attentionKey: `oa1_${"3".repeat(64)}`,
      display: {
        title: "Artwork review required",
        detail: "An artwork submission is waiting for review.",
      },
      kind: "artwork",
      actionCode: "artwork_review",
      subject: {
        type: "placement",
        id: "00000000-0000-4000-8000-000000000212",
        campaignId: campaignB,
      },
    }),
  ]);
  mocks.loadClientRequestAttention.mockResolvedValue([]);
  mocks.loadServiceOperationalAttention.mockResolvedValue([serviceAttention()]);

  mocks.loadOperationalSummary.mockResolvedValue([
    summary(),
    summary({
      summaryCode: "financially_satisfied_placements",
      kind: "financial",
      displayLabel: "Financially satisfied placements",
      count: "2",
      countNumber: 2,
    }),
  ]);
  mocks.loadTaskOperationalFollowUp.mockResolvedValue([
    followUp({
      taskId: "30000000-0000-4000-8000-000000000101",
      title: "Escalate campaign proof",
      isOverdue: true,
      priority: "urgent",
    }),
  ]);
  mocks.loadTaskAssignableMembersForCreation.mockResolvedValue([
    {
      membershipId: "00000000-0000-4000-8000-000000000777",
      displayName: "Atlas Owner",
      role: "owner",
    },
  ]);
  mocks.loadCommandCenterEvaluation.mockResolvedValue({
    evaluatedAt: "2026-08-19T12:00:00.000Z",
    workflowCount: 3,
    serviceCount: 1,
    taskCount: 1,
    complete: true,
    noVisibleAttention: false,
  });
  mocks.loadFirstUseReadiness.mockResolvedValue({
    setupState: "action_required",
    projection: "detailed",
    timezoneState: "confirmed",
    hasActiveService: true,
    hasActiveClient: true,
    hasActiveClientService: false,
    hasActiveObligation: false,
  });
  mocks.loadCurrentManagedServiceContext.mockResolvedValue(null);
  mocks.loadWorkspaceModuleAccess.mockResolvedValue({ clientOperations: true, directMail: true });
  mocks.loadGeneralSalesOpportunities.mockResolvedValue({
    opportunities: [],
    evaluatedOpportunityCount: 0,
    isTruncated: false,
    evaluationComplete: true,
  });
  mocks.loadWonSaleOnboardingPortfolio.mockResolvedValue({
    items: [],
    evaluatedCount: 0,
    isTruncated: false,
    evaluationComplete: true,
    resultsComplete: true,
  });
});

describe("dashboard command center page", () => {
  it("calls attention and summary loaders exactly once", async () => {
    await renderPage();

    expect(mocks.loadOperationalAttention).toHaveBeenCalledTimes(1);
    expect(mocks.loadOperationalAttention).toHaveBeenCalledWith(100);
    expect(mocks.loadServiceOperationalAttention).toHaveBeenCalledTimes(1);
    expect(mocks.loadServiceOperationalAttention).toHaveBeenCalledWith(100);
    expect(mocks.loadOperationalSummary).toHaveBeenCalledTimes(1);
    expect(mocks.loadTaskOperationalFollowUp).toHaveBeenCalledTimes(1);
    expect(mocks.loadTaskOperationalFollowUp).toHaveBeenCalledWith(100);
    expect(mocks.loadTaskAssignableMembersForCreation).toHaveBeenCalledTimes(1);
    expect(mocks.loadFirstUseReadiness).toHaveBeenCalledTimes(1);
    expect(mocks.loadWorkspaceModuleAccess).toHaveBeenCalledTimes(1);
    expect(mocks.loadGeneralSalesOpportunities).toHaveBeenCalledTimes(1);
    expect(mocks.loadWonSaleOnboardingPortfolio).toHaveBeenCalledTimes(1);
  });

  it("renders one onboarding next step and suppresses duplicate terminal Sales attention", async () => {
    const opportunityKey = `msp1_${"9".repeat(64)}`;
    mocks.loadGeneralSalesOpportunities.mockResolvedValueOnce({
      opportunities: [{
        opportunityKey,
        title: "Fictional won agreement",
        partyName: "Fictional Client",
        stage: "won",
        ownerName: "Sam Sales",
        nextAction: null,
        nextActionDueAt: null,
        urgency: "terminal",
        primaryServiceName: "Website Care",
        additionalServiceCount: 0,
        estimatedValueCents: null,
        currency: null,
        canViewValue: true,
        version: 4,
      }],
      evaluatedOpportunityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    mocks.loadWonSaleOnboardingPortfolio.mockResolvedValueOnce({
      items: [{
        opportunityKey,
        opportunityTitle: "Fictional won agreement",
        clientName: "Fictional Client",
        wonVersion: 4,
        state: "decision_required",
        soldServiceCount: 0,
        handoffCount: 0,
      }],
      evaluatedCount: 1,
      isTruncated: false,
      evaluationComplete: true,
      resultsComplete: true,
    });

    const html = await renderPage();
    expect(html.match(/Fictional won agreement/g)).toHaveLength(1);
    expect(html).toContain("Decide whether managed Service onboarding is required");
    expect(html).not.toContain("No active action");
  });

  it("keeps sales-only onboarding blocked and free of operational counts", async () => {
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: { id: "00000000-0000-4000-8000-000000000012", role: "salesperson", status: "active" },
      supabase: createSupabaseCampaignLookup([]).client,
    });
    mocks.loadWonSaleOnboardingPortfolio.mockResolvedValueOnce({
      items: [{ opportunityKey: `msp1_${"8".repeat(64)}`, opportunityTitle: "Won Service agreement", clientName: "Fictional Client", wonVersion: 2, state: "services_confirmed", soldServiceCount: 3, handoffCount: 0 }],
      evaluatedCount: 1, isTruncated: false, evaluationComplete: true, resultsComplete: true,
    });

    const html = await renderPage();
    expect(html).toContain("Service Delivery review required");
    expect(html).not.toContain("0 of 3 sold Services");
  });

  it("renders current Sales next actions and blocks health on an incomplete queue", async () => {
    mocks.loadGeneralSalesOpportunities.mockResolvedValueOnce({
      opportunities: [{
        opportunityKey: `msp1_${"e".repeat(64)}`,
        title: "Fictional growth proposal",
        partyName: "Atlas Dental",
        stage: "proposal",
        ownerName: "Sam Sales",
        nextAction: "Review the proposal",
        nextActionDueAt: "2026-08-24T15:00:00.000Z",
        urgency: "overdue",
        primaryServiceName: "Website Care",
        additionalServiceCount: 0,
        estimatedValueCents: null,
        currency: null,
        canViewValue: true,
        version: 2,
      }],
      evaluatedOpportunityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    let html = await renderPage();
    expect(html).toContain("Sales Opportunity Attention");
    expect(html).toContain("Fictional growth proposal");
    expect(html).toContain("Open Opportunity");

    mocks.loadGeneralSalesOpportunities.mockResolvedValueOnce({
      opportunities: [{
        opportunityKey: `msp1_${"f".repeat(64)}`,
        title: "Upcoming renewal proposal",
        partyName: "Atlas Dental",
        stage: "proposal",
        ownerName: "Sam Sales",
        nextAction: "Prepare the renewal proposal",
        nextActionDueAt: "2026-09-24T15:00:00.000Z",
        urgency: "upcoming",
        primaryServiceName: "Website Care",
        additionalServiceCount: 0,
        estimatedValueCents: null,
        currency: null,
        canViewValue: true,
        version: 1,
      }],
      evaluatedOpportunityCount: 1,
      isTruncated: false,
      evaluationComplete: true,
    });
    html = await renderPage();
    expect(html).toContain("Attention signals</p><p class=\"mt-1 text-3xl font-black tracking-tight\">4</p>");
    expect(html).toContain("Immediate</p><p class=\"mt-1 text-3xl font-black tracking-tight\">5</p>");

    mocks.loadGeneralSalesOpportunities.mockRejectedValueOnce(new Error("private SQL"));
    mocks.loadOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([]);
    mocks.loadCommandCenterEvaluation.mockResolvedValueOnce({
      evaluatedAt: "2026-08-19T12:00:00.000Z", workflowCount: 0,
      serviceCount: 0, taskCount: 0, complete: true, noVisibleAttention: true,
    });
    html = await renderPage();
    expect(html).toContain("Opportunity attention is incomplete");
    expect(html).not.toContain("No current attention required");
    expect(html).not.toContain("private SQL");
  });

  it("omits disabled Client Operations surfaces without claiming a healthy queue", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: false,
      directMail: true,
    });
    mocks.loadOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([]);

    const html = await renderPage();

    expect(mocks.loadServiceOperationalAttention).not.toHaveBeenCalled();
    expect(mocks.loadCommandCenterEvaluation).not.toHaveBeenCalled();
    expect(mocks.loadFirstUseReadiness).not.toHaveBeenCalled();
    expect(html).not.toContain("Service Operational Attention");
    expect(html).not.toContain("Workspace setup");
    expect(html).not.toContain("No current attention required");
    expect(html).toContain("Authoritative workflow exceptions and Tasks");
  });

  it("omits private Direct Mail loaders and surfaces without claiming a healthy queue", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: true,
      directMail: false,
    });
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([]);

    const html = await renderPage();

    expect(mocks.loadOperationalAttention).not.toHaveBeenCalled();
    expect(mocks.loadOperationalSummary).not.toHaveBeenCalled();
    expect(mocks.loadCommandCenterEvaluation).not.toHaveBeenCalled();
    expect(mocks.loadServiceOperationalAttention).toHaveBeenCalledWith(100);
    expect(mocks.loadFirstUseReadiness).toHaveBeenCalledOnce();
    expect(html).not.toContain("Workflow Attention");
    expect(html).not.toContain("Progress / Handled Evidence");
    expect(html).not.toContain("Add advertiser");
    expect(html).not.toContain("New campaign");
    expect(html).not.toContain("No current attention required");
    expect(html).toContain("Authoritative service obligations and Tasks");
  });

  it("keeps Task and first-use content out of a managed Service Delivery context", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: true,
      directMail: false,
    });
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce({
      providerName: "304 Growth Systems",
      clientName: "Atlas Client",
      effectiveRole: "administrator",
      scopes: ["service_delivery"],
    });

    const html = await renderPage();

    expect(mocks.loadServiceOperationalAttention).toHaveBeenCalledWith(100);
    expect(mocks.loadTaskOperationalFollowUp).not.toHaveBeenCalled();
    expect(mocks.loadTaskAssignableMembersForCreation).not.toHaveBeenCalled();
    expect(mocks.loadFirstUseReadiness).not.toHaveBeenCalled();
    expect(html).toContain("Authoritative Service Delivery work within this operator assignment.");
    expect(html).not.toContain("Task Follow-Up");
    expect(html).not.toContain("Workspace setup");
    expect(html).not.toContain("No current attention required");
  });

  it("renders critical/overdue and action-required sections without a coming-soon section", async () => {
    const html = await renderPage();

    expect(html).toContain("Operations Command Center");
    expect(html).toContain("Needs Attention");
    expect(html).toContain("Today&#x27;s operator brief");
    expect(html).toContain("Workflow Attention");
    expect(html).toContain("Critical / Overdue");
    expect(html).toContain("Action Required");
    expect(html).toContain("Progress / Handled Evidence");
    expect(html).not.toContain("Coming Soon");
  });

  it("renders due-today in action required and avoids overdue duplication", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        attentionKey: `oa1_${"4".repeat(64)}`,
        conditionCode: "sales_inventory_overdue",
        display: {
          title: "Overdue inventory",
          detail: "Past-due inventory action is required.",
        },
        severity: "action_required",
        deadline: { dueOn: "2026-08-08", dueAt: null, daysUntilDue: -2 },
      }),
      attention({
        attentionKey: `oa1_${"5".repeat(64)}`,
        conditionCode: "sales_inventory_due_today",
        display: {
          title: "Due today inventory",
          detail: "Inventory action is due today.",
        },
        severity: "action_required",
        deadline: { dueOn: "2026-08-08", dueAt: null, daysUntilDue: 0 },
      }),
    ]);

    const html = await renderPage();

    expect(html).toContain("Due today");
    expect(html).toContain("2 days overdue");

    const criticalSection = html.split("Critical / Overdue")[1] ?? "";
    const actionSection = html.split("Action Required")[1] ?? "";
    expect(criticalSection).toContain("Overdue inventory");
    expect(actionSection).toContain("Due today inventory");
    expect(actionSection).not.toContain("Overdue inventory");
  });

  it("uses a bounded unique campaign-name lookup and avoids N+1 queries", async () => {
    const lookup = createSupabaseCampaignLookup([
      { id: campaignA, name: "Atlas Spring Mailer" },
      { id: campaignB, name: "Atlas Summer Mailer" },
    ]);

    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000010",
        role: "owner",
        status: "active",
      },
      supabase: lookup.client,
    });

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({ subject: { type: "campaign", id: campaignA, campaignId: campaignA } }),
      attention({
        attentionKey: `oa1_${"6".repeat(64)}`,
        subject: { type: "campaign", id: campaignA, campaignId: campaignA },
      }),
      attention({
        attentionKey: `oa1_${"7".repeat(64)}`,
        subject: { type: "campaign", id: campaignB, campaignId: campaignB },
      }),
    ]);

    const html = await renderPage();

    expect(lookup.fromQuery).toHaveBeenCalledTimes(1);
    expect(lookup.fromQuery).toHaveBeenCalledWith("campaigns");
    expect(lookup.eqQuery).toHaveBeenCalledWith("organization_id", organizationId);
    expect(lookup.inQuery).toHaveBeenCalledTimes(1);
    expect(lookup.inQuery.mock.calls[0][0]).toBe("id");
    expect(lookup.inQuery.mock.calls[0][1]).toEqual([campaignA, campaignB]);
    expect(html).toContain("Campaign: Atlas Spring Mailer");
    expect(html).toContain("Campaign: Atlas Summer Mailer");
    expect(html).toContain("[overflow-wrap:anywhere]");
    expect(html).toContain('aria-label="View Campaign: Campaign release required"');
  });

  it("does not render a campaign name returned outside the requested attention ids", async () => {
    const foreignCampaignId = "00000000-0000-4000-8000-000000000999";
    const lookup = createSupabaseCampaignLookup([
      { id: foreignCampaignId, name: "Foreign Organization Campaign" },
    ]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000010",
        role: "owner",
        status: "active",
      },
      supabase: lookup.client,
    });
    mocks.loadOperationalAttention.mockResolvedValueOnce([attention()]);

    const html = await renderPage();

    expect(lookup.eqQuery).toHaveBeenCalledWith("organization_id", organizationId);
    expect(html).not.toContain("Foreign Organization Campaign");
  });

  it("omits unsafe campaign context without hiding the attention item", async () => {
    const lookup = createSupabaseCampaignLookup([
      { id: campaignA, name: `Campaign ${campaignB}` },
    ]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000010",
        role: "owner",
        status: "active",
      },
      supabase: lookup.client,
    });
    mocks.loadOperationalAttention.mockResolvedValueOnce([attention()]);

    const html = await renderPage();
    expect(html).toContain("Campaign release required");
    expect(html).not.toContain(`Campaign ${campaignB}`);
  });

  it("accepts a valid decomposed-Unicode campaign name", async () => {
    const decomposedName = "Cafe\u0301 Mailer";
    const lookup = createSupabaseCampaignLookup([
      { id: campaignA, name: decomposedName },
    ]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000010",
        role: "owner",
        status: "active",
      },
      supabase: lookup.client,
    });
    mocks.loadOperationalAttention.mockResolvedValueOnce([attention()]);

    const html = await renderPage();
    expect(html).toContain(`Campaign: ${decomposedName}`);
  });

  it("renders a separate task follow-up section without merging counts", async () => {
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([
      followUp({
        taskId: "30000000-0000-4000-8000-000000000201",
        title: "Overdue task",
        isOverdue: true,
      }),
      followUp({
        taskId: "30000000-0000-4000-8000-000000000202",
        title: "Inactive task",
        assigneeInactive: true,
        assigneeDisplayName: "Former Member (inactive)",
        priority: "normal",
      }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Workflow Attention");
    expect(html).toContain("Service Operational Attention");
    expect(html).toContain("Task Follow-Up");
    expect(html).toContain("Overdue task");
    expect(html).toContain("Inactive task");
    expect(html).not.toContain("Needs Attention =");
  });

  it("keeps Service Operational Attention separate from F1 and F6A", async () => {
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([
      serviceAttention({
        activeTaskHandoff: {
          status: "in_progress",
          title: "Coordinate the monthly review",
          assigneeDisplayName: "Atlas Owner",
        },
      }),
      serviceAttention({
        attentionKey: `soa1_${"b".repeat(64)}`,
        conditionCode: "service_occurrence_due_today",
        subject: {
          type: "service_obligation_occurrence",
          id: "50000000-0000-4000-8000-000000000002",
        },
        display: {
          title: "Weekly Website Check is due today",
          detail: "Atlas Client · Website Care · scheduled 2026-08-14",
        },
        scheduledOn: "2026-08-14",
        daysRelative: 0,
      }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Workflow Attention");
    expect(html).toContain("Service Operational Attention");
    expect(html).toContain("Task Follow-Up");
    expect(html).toContain("Monthly Website Review is overdue");
    expect(html).toContain("Weekly Website Check is due today");
    expect(html).toContain("Coordinate the monthly review");
    expect(html).not.toContain("Create occurrence task");
  });

  it("derives one independent summary count and detailed item per attention domain", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        display: {
          title: "Workflow-only inventory review",
          detail: "Authoritative F1 workflow condition.",
        },
      }),
    ]);
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([
      serviceAttention({
        display: {
          title: "Service-only occurrence review is overdue",
          detail: "Authoritative G5 Service Occurrence condition.",
        },
      }),
    ]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([
      followUp({ title: "Task-only elevated follow-up" }),
    ]);

    const html = await renderPage();
    expect(html).toMatch(/Workflow Attention<\/p><p[^>]*>1<\/p>/);
    expect(html).toMatch(/Service Operational Attention<\/p><p[^>]*>1<\/p>/);
    expect(html).toMatch(/Task Follow-Up<\/p><p[^>]*>1<\/p>/);

    const workflowStart = html.indexOf(">Workflow Attention</h2>");
    const serviceStart = html.indexOf(">Service Operational Attention</h2>");
    const taskStart = html.indexOf(">Task Follow-Up</h2>");
    expect(workflowStart).toBeGreaterThan(-1);
    expect(serviceStart).toBeGreaterThan(workflowStart);
    expect(taskStart).toBeGreaterThan(serviceStart);

    const workflowSection = html.slice(workflowStart, serviceStart);
    const serviceSection = html.slice(serviceStart, taskStart);
    const taskSection = html.slice(taskStart);
    expect(workflowSection).toContain("Workflow-only inventory review");
    expect(workflowSection).not.toContain("Service-only occurrence review");
    expect(workflowSection).not.toContain("Task-only elevated follow-up");
    expect(serviceSection).toContain("Service-only occurrence review");
    expect(serviceSection).not.toContain("Workflow-only inventory review");
    expect(serviceSection).not.toContain("Task-only elevated follow-up");
    expect(taskSection).toContain("Task-only elevated follow-up");
    expect(taskSection).not.toContain("Workflow-only inventory review");
    expect(taskSection).not.toContain("Service-only occurrence review");
  });

  it("uses only the accepted Service loader with no direct Service or Task query", async () => {
    const lookup = createSupabaseCampaignLookup([]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000010",
        role: "owner",
        status: "active",
      },
      supabase: lookup.client,
    });
    mocks.loadOperationalAttention.mockResolvedValueOnce([]);

    await renderPage();

    expect(mocks.loadServiceOperationalAttention).toHaveBeenCalledTimes(1);
    expect(lookup.fromQuery).not.toHaveBeenCalled();
  });

  it("follows the existing safe dashboard failure behavior", async () => {
    mocks.loadServiceOperationalAttention.mockRejectedValueOnce(
      new Error("safe dashboard query failure"),
    );
    await expect(renderPage()).rejects.toThrow("safe dashboard query failure");
  });

  it("shows Service attention truncation independently", async () => {
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce(
      Array.from({ length: 100 }, (_, index) => serviceAttention({
        attentionKey: `soa1_${index.toString(16).padStart(64, "0")}`,
        subject: {
          type: "service_obligation_occurrence",
          id: `50000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
        },
      })),
    );

    const html = await renderPage();
    expect(html).toContain("Showing the first 100 Service attention items.");
  });

  it("shows the neutral task follow-up truncation state", async () => {
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce(
      Array.from({ length: 100 }, (_, index) => followUp({
        taskId: `30000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
        title: `Task ${index + 1}`,
      })),
    );

    const html = await renderPage();
    expect(html).toContain("100+");
    expect(html).toContain("Task Follow-Up");
  });

  it("skips campaign-name lookup when attention has no campaign id", async () => {
    const lookup = createSupabaseCampaignLookup([]);

    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000010",
        role: "owner",
        status: "active",
      },
      supabase: lookup.client,
    });

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        subject: {
          type: "organization_configuration",
          id: "00000000-0000-4000-8000-000000000211",
          campaignId: null,
        },
        actionCode: "system_investigate",
        canAct: false,
      }),
    ]);

    await renderPage();
    expect(lookup.fromQuery).not.toHaveBeenCalled();
  });

  it("renders can_act false items without direct action affordances", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        kind: "financial",
        actionCode: "financial_resolve",
        canAct: false,
        display: {
          title: "Payment coordination required",
          detail: "Payment action is required before this reservation can progress.",
        },
      }),
    ]);

    const html = await renderPage();
    expect(html).not.toContain("Open Payments");
    expect(html).not.toContain("View Campaign");
    expect(html).toContain("Next action: Resolve the payment blocker");
    expect(html).toContain("Blocked here: your role cannot perform this action.");
  });

  it("updates the operator action when authoritative workflow attention transitions", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        kind: "financial",
        actionCode: "financial_resolve",
        canAct: false,
        display: {
          title: "Payment coordination required",
          detail: "Payment action is required before this reservation can progress.",
        },
      }),
    ]);

    const awaitingPaymentCoordination = await renderPage();
    expect(awaitingPaymentCoordination).toContain("Payment coordination required");
    expect(awaitingPaymentCoordination).toContain("Next action: Resolve the payment blocker");
    expect(awaitingPaymentCoordination).not.toContain("Open Artwork");

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        kind: "artwork",
        actionCode: "artwork_review",
        display: {
          title: "Artwork review required",
          detail: "The current immutable artwork version is ready for review.",
        },
      }),
    ]);

    const awaitingArtworkReview = await renderPage();
    expect(awaitingArtworkReview).toContain("Artwork review required");
    expect(awaitingArtworkReview).toContain("Next action: Review the current artwork");
    expect(awaitingArtworkReview).toContain('href="/artwork?focus=ccn1_');
    expect(awaitingArtworkReview).not.toContain("Payment coordination required");
  });

  it("treats a same-day timestamp overdue condition as urgent", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        conditionCode: "artwork_submission_overdue",
        kind: "artwork",
        actionCode: "artwork_version_record",
        deadline: {
          dueOn: null,
          dueAt: "2026-08-18T01:00:00.000Z",
          daysUntilDue: 0,
        },
      }),
    ]);

    const html = await renderPage();
    const criticalSection = html.split("Critical / Overdue")[1] ?? "";
    expect(criticalSection).toContain("Overdue today");
    expect(criticalSection).toContain("Record the artwork version");
  });

  it("links actionable timezone attention to the selected Organization settings", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        conditionCode: "organization_timezone_invalid",
        kind: "system",
        severity: "critical",
        actionCode: "system_investigate",
        canAct: true,
        subject: {
          type: "organization_configuration",
          id: organizationId,
          campaignId: null,
        },
      }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Next action: Correct the organization timezone configuration");
    expect(html).toContain('href="/organizations/settings#timezone"');
    expect(html).toContain("Manage Timezone");
  });

  it("does not render a healthy state while timezone confirmation needs attention", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        conditionCode: "organization_timezone_unconfirmed",
        kind: "system",
        severity: "critical",
        actionCode: "system_investigate",
        canAct: true,
        subject: {
          type: "organization_configuration",
          id: organizationId,
          campaignId: null,
        },
      }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Next action: Confirm the organization timezone");
    expect(html).toContain('href="/organizations/settings#timezone"');
    expect(html).not.toContain("Nothing needs attention right now");
  });

  it("shows a safe truncation banner at the attention limit", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce(
      Array.from({ length: 100 }, (_, index) => attention({
        attentionKey: `oa1_${String(index).padStart(64, "9")}`,
      })),
    );

    const html = await renderPage();
    expect(html).toContain("Showing the first 100 attention items");
  });

  it("uses a safe empty-state message", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([]);

    const html = await renderPage();
    expect(html).toContain("No workflow attention items are visible for your role right now.");
  });

  it("keeps salesperson scope personal and hides campaigns-affected section", async () => {
    const lookup = createSupabaseCampaignLookup([{ id: campaignA, name: "Atlas Spring Mailer" }]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000012",
        role: "salesperson",
        status: "active",
      },
      supabase: lookup.client,
    });

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        queueScope: "personal",
        kind: "sales",
        actionCode: "campaign_fill_inventory",
      }),
    ]);
    mocks.loadOperationalSummary.mockResolvedValueOnce([]);

    const html = await renderPage();
    expect(html).not.toContain("Campaigns Affected");
  });

  it("renders finance-focused attention and summary without unrelated queues", async () => {
    const lookup = createSupabaseCampaignLookup([{ id: campaignA, name: "Atlas Spring Mailer" }]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000013",
        role: "finance",
        status: "active",
      },
      supabase: lookup.client,
    });

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        kind: "financial",
        display: {
          title: "Receipt clearance required",
          detail: "A receipt must be cleared before allocation.",
        },
        actionCode: "financial_receipt_clear",
        subject: {
          type: "placement",
          id: "00000000-0000-4000-8000-000000000221",
          campaignId: campaignA,
        },
      }),
    ]);
    mocks.loadOperationalSummary.mockResolvedValueOnce([
      summary(),
      summary({
        summaryCode: "financially_satisfied_placements",
        kind: "financial",
        displayLabel: "Financially satisfied placements",
        count: "1",
        countNumber: 1,
      }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Receipt clearance required");
    expect(html).toContain("Financially satisfied placements");
    expect(html).toContain('href="/payments?focus=ccn1_');
    expect(html.replace(/<[^>]+>/g, " ")).not.toContain(
      "00000000-0000-4000-8000-000000000221",
    );
    expect(html).not.toContain("Open Artwork");
  });

  it("renders sales manager with sales/artwork coordination and no exact finance summary", async () => {
    const lookup = createSupabaseCampaignLookup([{ id: campaignA, name: "Atlas Spring Mailer" }]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000014",
        role: "sales_manager",
        status: "active",
      },
      supabase: lookup.client,
    });

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        kind: "sales",
        display: {
          title: "Placement confirmation required",
          detail: "This reservation is ready for controlled confirmation.",
        },
        actionCode: "placement_confirm",
      }),
      attention({
        attentionKey: `oa1_${"8".repeat(64)}`,
        kind: "production",
        canAct: false,
        display: {
          title: "Production blocked",
          detail: "Financial requirements are blocking production.",
        },
        actionCode: "campaign_production_review",
      }),
    ]);
    mocks.loadOperationalSummary.mockResolvedValueOnce([
      summary({ summaryCode: "active_campaigns", kind: "general", displayLabel: "Active campaigns" }),
      summary({ summaryCode: "inventory_finalized", kind: "sales", displayLabel: "Inventory finalized" }),
      summary({ summaryCode: "artwork_print_ready", kind: "artwork", displayLabel: "Artwork print-ready placements" }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Placement confirmation required");
    expect(html).toContain("Financial requirements are blocking production.");
    expect(html).not.toContain("Financially satisfied placements");
  });

  it("renders designer with artwork/production focus and no exact finance summary", async () => {
    const lookup = createSupabaseCampaignLookup([{ id: campaignA, name: "Atlas Spring Mailer" }]);
    mocks.getCurrentContext.mockResolvedValueOnce({
      organizationId,
      membership: {
        id: "00000000-0000-4000-8000-000000000015",
        role: "designer",
        status: "active",
      },
      supabase: lookup.client,
    });

    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        kind: "artwork",
        display: {
          title: "Artwork review required",
          detail: "An artwork submission is waiting for review.",
        },
        actionCode: "artwork_review",
      }),
      attention({
        attentionKey: `oa1_${"7".repeat(64)}`,
        kind: "production",
        display: {
          title: "Production package required",
          detail: "Create the immutable production package.",
        },
        actionCode: "production_package_create",
      }),
    ]);
    mocks.loadOperationalSummary.mockResolvedValueOnce([
      summary({ summaryCode: "artwork_print_ready", kind: "artwork", displayLabel: "Artwork print-ready placements" }),
      summary({ summaryCode: "production_packages_prepared", kind: "production", displayLabel: "Production packages prepared" }),
    ]);

    const html = await renderPage();
    expect(html).toContain("Artwork review required");
    expect(html).toContain("Production package required");
    expect(html).not.toContain("Financially satisfied placements");
  });

  it("does not leak raw internal ids in visible text", async () => {
    const html = await renderPage();
    const textOnly = html.replace(/<[^>]+>/g, " ");

    expect(textOnly).not.toContain("00000000-0000-4000-8000-000000000111");
    expect(textOnly).not.toContain("00000000-0000-4000-8000-000000000211");
  });

  it("adds create-task secondary affordance without changing attention grouping", async () => {
    const html = await renderPage();
    expect(html).toContain("Critical / Overdue");
    expect(html).toContain("Action Required");
    expect(html).toContain("Create Task");
  });

  it("counts a correlated workflow Task once and keeps it on the workflow card", async () => {
    const correlationKey = `cc1_${"e".repeat(64)}`;
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        correlationKey,
        activeTaskHandoff: { status: "open", title: "Restricted Task follow-up" },
      }),
    ]);
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([
      followUp({ correlationKey, title: "Restricted Task follow-up", titleRedacted: true }),
    ]);

    const html = await renderPage();
    expect(html).toMatch(/Attention signals<\/p><p[^>]*>1<\/p>/);
    expect(html).toContain("Active Task handoff: Restricted Task follow-up");
    expect(html).not.toContain("Escalate campaign proof");
  });

  it("separates upcoming work from immediate intervention", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([
      attention({
        urgencyWindow: "upcoming",
        conditionCode: "campaign_mailing_record_upcoming",
        display: {
          title: "Campaign mailing record is upcoming",
          detail: "Prepare the lifecycle transition.",
          contextLabel: "Atlas Spring Mailer",
        },
        deadline: { dueOn: "2026-08-26", dueAt: null, daysUntilDue: 7 },
        actionCode: "campaign_record_mailing",
      }),
    ]);
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([]);

    const html = await renderPage();
    expect(html).toContain("Upcoming (next 7 local days)");
    expect(html).toContain("Campaign mailing record is upcoming");
    expect(html).toMatch(/Immediate<\/p><p[^>]*>0<\/p>/);
  });

  it("claims no current attention only when every authoritative queue is empty", async () => {
    mocks.loadOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([]);
    mocks.loadCommandCenterEvaluation.mockResolvedValueOnce({
      evaluatedAt: "2026-08-19T12:00:00.000Z",
      workflowCount: 0,
      serviceCount: 0,
      taskCount: 0,
      complete: true,
      noVisibleAttention: true,
    });

    const html = await renderPage();
    expect(html).toContain("No current attention required");
    expect(html).toContain("complete Command Center window");
    expect(html).toContain("Build the pilot foundation");
    expect(html).toContain("Assign and activate a Service for a Client");
  });

  it("fails the Client Request queue closed when its authoritative read is unavailable", async () => {
    mocks.loadClientRequestAttention.mockRejectedValueOnce(new Error("query failed"));
    mocks.loadOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadServiceOperationalAttention.mockResolvedValueOnce([]);
    mocks.loadTaskOperationalFollowUp.mockResolvedValueOnce([]);
    mocks.loadCommandCenterEvaluation.mockResolvedValueOnce({
      evaluatedAt: "2026-08-19T12:00:00.000Z",
      workflowCount: 0,
      serviceCount: 0,
      taskCount: 0,
      complete: true,
      noVisibleAttention: true,
    });

    const html = await renderPage();
    expect(html).toContain("Client Request attention is unavailable");
    expect(html).toContain("Do not rely on this section as a complete health signal");
    expect(html).not.toContain("No current attention required");
    expect(html).not.toContain("No Client Request attention is visible in this bounded view");
  });

  it("renders only a coarse administrator blocker for other internal roles", async () => {
    mocks.loadFirstUseReadiness.mockResolvedValueOnce({
      setupState: "administrator_required",
      projection: "coarse",
      timezoneState: null,
      hasActiveService: null,
      hasActiveClient: null,
      hasActiveClientService: null,
      hasActiveObligation: null,
    });

    const html = await renderPage();
    expect(html).toContain("Workspace setup needs administrator attention");
    expect(html).not.toContain("Establish the first actionable Service Obligation");
  });
});
