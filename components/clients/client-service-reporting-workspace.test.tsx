// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: vi.fn() }) }));
vi.mock("@/app/client-service-report-actions", () => ({ finalizeClientServiceReportAction: vi.fn() }));
import { ClientServiceReportingWorkspace } from "./client-service-reporting-workspace";

afterEach(cleanup);

const completeEvidence = {
  salesEvidence: {
    applicable: true, complete: true, leadReceivedCount: 4,
    firstContactCompletedCount: 3, awaitingFirstContactCount: 1,
    overdueFirstContactCount: 1, followUpCompletedCount: 2,
    overdueFollowUpCount: 1, leadQualifiedCount: 2,
    leadDisqualifiedCount: 1, leadConvertedCount: 1,
    opportunityCreatedCount: 4, opportunityOpenCount: 2,
    opportunityWonCount: 1, opportunityLostCount: 1,
    opportunityOverdueNextActionCount: 1,
    opportunityStageDistribution: {
      new: 1, qualified: 1, proposal: 0, decision: 0, won: 1, lost: 1,
    },
  },
  onboardingEvidence: {
    applicable: true, complete: true, decisionRequiredCount: 1,
    noOnboardingDecisionCount: 0, soldServiceConfirmedCount: 2,
    serviceHandoffPendingCount: 1, serviceHandoffCompletedCount: 1,
    existingServiceLinkedCount: 0,
  },
};
const report = { reportKey: `msp1_${"a".repeat(64)}`, snapshotKey: `msp1_${"b".repeat(64)}`,
  supersedesSnapshotKey: null, clientServiceKey: `msp1_${"c".repeat(64)}`, revision: 1, isCurrent: true,
  windowStart: "2026-07-01", windowEnd: "2026-07-31", organizationTimezone: "America/New_York",
  clientName: "Acme Dental", serviceCode: "website_care", serviceName: "Website Care", serviceStatus: "active",
  priority: "healthy" as const, derivedSummary: "Four scheduled items: four completed.",
  operatorSummary: "Delivery remained on schedule.", operatorPriorities: "Review August content.",
  expectedCount: 4, satisfiedCount: 4, waivedCount: 0, openCount: 0, overdueCount: 0,
  standardRequestCount: 1, finalizedAt: "2026-08-01T14:00:00.000Z", evaluatedReportCount: 1,
  isTruncated: false, evaluationComplete: true, ...completeEvidence };

const incompletePreview = {
  clientServiceKey: `msp1_${"d".repeat(64)}`, currentReportRevision: 0,
  clientName: "Acme Dental", serviceCode: "care", serviceName: "Care",
  serviceStatus: "active", organizationTimezone: null, localToday: null,
  priority: "incomplete" as const,
  derivedSummary: "Report preview is incomplete and cannot be finalized.",
  expectedCount: null, satisfiedCount: null, waivedCount: null, openCount: null,
  overdueCount: null, standardRequestCount: null, evaluatedSourceCount: 0,
  isTruncated: false, evaluationComplete: false,
  salesEvidence: {
    applicable: false, complete: true, leadReceivedCount: null,
    firstContactCompletedCount: null, awaitingFirstContactCount: null,
    overdueFirstContactCount: null, followUpCompletedCount: null,
    overdueFollowUpCount: null, leadQualifiedCount: null,
    leadDisqualifiedCount: null, leadConvertedCount: null,
    opportunityCreatedCount: null, opportunityOpenCount: null,
    opportunityWonCount: null, opportunityLostCount: null,
    opportunityOverdueNextActionCount: null, opportunityStageDistribution: null,
  },
  onboardingEvidence: {
    applicable: true, complete: false, decisionRequiredCount: null,
    noOnboardingDecisionCount: null, soldServiceConfirmedCount: null,
    serviceHandoffPendingCount: null, serviceHandoffCompletedCount: null,
    existingServiceLinkedCount: null,
  },
};

describe("ClientServiceReportingWorkspace", () => {
  it("shows direct Clients finalized content without provider controls", () => {
    render(<ClientServiceReportingWorkspace providerMode={false} options={[]} preview={null} reports={[report]} />);
    expect(screen.getByText("Delivery remained on schedule.")).toBeTruthy();
    expect(screen.getByText("Review August content.")).toBeTruthy();
    expect(screen.getByText("Sales activity")).toBeTruthy();
    expect(screen.getByText("Service onboarding")).toBeTruthy();
    expect(screen.getByText("Leads received")).toBeTruthy();
    expect(screen.getByText("Existing Services linked")).toBeTruthy();
    expect(screen.queryByText("Preview report")).toBeNull();
  });
  it("shows provider preview and blocks incomplete finalization", () => {
    render(<ClientServiceReportingWorkspace providerMode options={[]} reports={[]}
      preview={incompletePreview} />);
    expect(screen.getByText("This preview is incomplete and cannot be finalized.")).toBeTruthy();
    expect(screen.getByText(/Sales activity is not included/)).toBeTruthy();
    expect(screen.getByText(/Service onboarding evidence is incomplete/)).toBeTruthy();
    expect(screen.getAllByText("Unavailable")).toHaveLength(3);
    expect(screen.queryByText("Leads received")).toBeNull();
    expect(screen.queryByText("Decisions required")).toBeNull();
    expect(screen.queryByText("Finalize immutable report")).toBeNull();
  });

  it("renders finalized hidden core delivery evidence as unavailable, never zero", () => {
    const redactedReport = {
      ...report,
      expectedCount: null,
      satisfiedCount: null,
      waivedCount: null,
      openCount: null,
      overdueCount: null,
      standardRequestCount: null,
      salesEvidence: incompletePreview.salesEvidence,
      onboardingEvidence: {
        ...incompletePreview.onboardingEvidence,
        applicable: false,
        complete: true,
      },
    };
    render(<ClientServiceReportingWorkspace providerMode={false} options={[]}
      preview={null} reports={[redactedReport]} />);
    expect(screen.getAllByText("Unavailable")).toHaveLength(4);
    expect(screen.queryByText("0", { exact: true })).toBeNull();
  });

  it("uses only supported safe aggregate language", () => {
    const { container } = render(<ClientServiceReportingWorkspace providerMode={false}
      options={[]} preview={null} reports={[report]} />);
    const content = container.textContent ?? "";
    expect(content).not.toMatch(/revenue|return on investment|cost per lead|conversion rate/i);
    expect(content).not.toMatch(/website performance|attribution|guaranteed impact/i);
    expect(content).not.toMatch(/provider actor|assignment|private note|internal id/i);
  });
});
