import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import { ClientSalesServiceLineage } from "./client-sales-service-lineage";

const opportunityKey = `msp1_${"a".repeat(64)}`;

describe("ClientSalesServiceLineage", () => {
  it("distinguishes Playbook handoff and preserved existing Service lineage", () => {
    const html = renderToStaticMarkup(<ClientSalesServiceLineage snapshot={{
      opportunities: [{
        opportunityKey,
        opportunityTitle: "Website care agreement",
        ownerName: "Sam Sales",
        wonAt: "2028-01-02T16:00:00.000Z",
        decisionOutcome: "services_confirmed",
        decisionRecordedAt: "2028-01-03T14:00:00.000Z",
        onboardingStatus: null,
        services: [{
          serviceName: "Website Care",
          onboardingStatus: "playbook_handoff_completed",
          clientServiceStatus: "active",
          playbookName: "Website Care Delivery",
          playbookVersion: 4,
          firstDueOn: "2028-01-10",
          currentObligationState: "active",
        }, {
          serviceName: "Search Strategy",
          onboardingStatus: "existing_service_linked",
          clientServiceStatus: "paused",
          playbookName: null,
          playbookVersion: null,
          firstDueOn: null,
          currentObligationState: "no_obligations",
        }],
      }],
      evaluatedRowCount: 2,
      isTruncated: false,
      evaluationComplete: true,
    }} />);
    for (const value of [
      "Won-Sale Service lineage", "Website care agreement", "Sam Sales",
      "Decision recorded", "Jan 3, 2028", "Playbook handoff complete",
      "Website Care Delivery", "Existing Service linked",
      "existing Service preserved", "Existing configuration preserved",
      "No obligations",
    ]) expect(html).toContain(value);
    expect(html).toContain(`href="/sales-opportunities/${opportunityKey}"`);
    expect(html.replace(/<[^>]+>/g, "")).not.toContain(opportunityKey);
    expect(html).not.toContain("resolution_key");
    expect(html).not.toContain("client-services/");
  });

  it("distinguishes decision-required, no-onboarding, and incomplete evidence", () => {
    const decision = renderToStaticMarkup(<ClientSalesServiceLineage snapshot={{
      opportunities: [{
        opportunityKey,
        opportunityTitle: "Consulting agreement",
        ownerName: null,
        wonAt: "2028-01-02T16:00:00.000Z",
        decisionOutcome: null,
        decisionRecordedAt: null,
        onboardingStatus: "decision_required",
        services: [],
      }],
      evaluatedRowCount: 1, isTruncated: false, evaluationComplete: true,
    }} />);
    expect(decision).toContain("Decision required");
    expect(decision).toContain("has not been recorded");

    const noOnboarding = renderToStaticMarkup(<ClientSalesServiceLineage snapshot={{
      opportunities: [{
        opportunityKey,
        opportunityTitle: "Consulting agreement",
        ownerName: "Sam Sales",
        wonAt: "2028-01-02T16:00:00.000Z",
        decisionOutcome: "no_onboarding",
        decisionRecordedAt: "2028-01-03T14:00:00.000Z",
        onboardingStatus: "no_onboarding",
        services: [],
      }],
      evaluatedRowCount: 1, isTruncated: false, evaluationComplete: true,
    }} />);
    expect(noOnboarding).toContain("No onboarding required");
    expect(noOnboarding).toContain("explicit no-onboarding decision");

    const incomplete = renderToStaticMarkup(<ClientSalesServiceLineage snapshot={{
      opportunities: [], evaluatedRowCount: 100,
      isTruncated: true, evaluationComplete: false,
    }} />);
    expect(incomplete).toContain("Lineage evidence is incomplete");
    expect(incomplete).toContain("completeness is not confirmed");
    expect(incomplete).not.toContain("All work");
  });
});
