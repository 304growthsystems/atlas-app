// @vitest-environment jsdom
import { render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: vi.fn() }) }));
vi.mock("@/app/client-service-report-actions", () => ({ finalizeClientServiceReportAction: vi.fn() }));
import { ClientServiceReportingWorkspace } from "./client-service-reporting-workspace";

const report = { reportKey: `msp1_${"a".repeat(64)}`, snapshotKey: `msp1_${"b".repeat(64)}`,
  supersedesSnapshotKey: null, clientServiceKey: `msp1_${"c".repeat(64)}`, revision: 1, isCurrent: true,
  windowStart: "2026-07-01", windowEnd: "2026-07-31", organizationTimezone: "America/New_York",
  clientName: "Acme Dental", serviceCode: "website_care", serviceName: "Website Care", serviceStatus: "active",
  priority: "healthy" as const, derivedSummary: "Four scheduled items: four completed.",
  operatorSummary: "Delivery remained on schedule.", operatorPriorities: "Review August content.",
  expectedCount: 4, satisfiedCount: 4, waivedCount: 0, openCount: 0, overdueCount: 0,
  standardRequestCount: 1, finalizedAt: "2026-08-01T14:00:00.000Z", evaluatedReportCount: 1,
  isTruncated: false, evaluationComplete: true };

describe("ClientServiceReportingWorkspace", () => {
  it("shows direct Clients finalized content without provider controls", () => {
    render(<ClientServiceReportingWorkspace providerMode={false} options={[]} preview={null} reports={[report]} />);
    expect(screen.getByText("Delivery remained on schedule.")).toBeTruthy();
    expect(screen.getByText("Review August content.")).toBeTruthy();
    expect(screen.queryByText("Preview report")).toBeNull();
  });
  it("shows provider preview and blocks incomplete finalization", () => {
    render(<ClientServiceReportingWorkspace providerMode options={[]} reports={[]} preview={{
      clientServiceKey: `msp1_${"d".repeat(64)}`, currentReportRevision: 0, clientName: "Acme Dental",
      serviceCode: "care", serviceName: "Care", serviceStatus: "active", organizationTimezone: null,
      localToday: null, priority: "incomplete", derivedSummary: "Report preview is incomplete and cannot be finalized.",
      expectedCount: 0, satisfiedCount: 0, waivedCount: 0, openCount: 0, overdueCount: 0,
      standardRequestCount: null, evaluatedSourceCount: 0, isTruncated: false, evaluationComplete: false,
    }} />);
    expect(screen.getByText("This preview is incomplete and cannot be finalized.")).toBeTruthy();
    expect(screen.queryByText("Finalize immutable report")).toBeNull();
  });
});
