import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import { ManagedSalesFirstUsePanel } from "@/components/pipeline/managed-sales-first-use";
import type { ManagedSalesFirstUse } from "@/lib/managed-sales-first-use";

const KEY = `msp1_${"b".repeat(64)}`;
const initial: ManagedSalesFirstUse = {
  salesScopeState: "active",
  eligibleOwnerState: "ready",
  manualIntakeState: "ready",
  trustedIntakeState: "awaiting_platform_provisioning",
  serviceDeliveryScopeState: "required",
  leadReceivedState: "pending",
  contactRecordedState: "pending",
  qualificationState: "pending",
  opportunityConversionState: "pending",
  clientLinkageState: "pending",
  onboardingDecisionState: "pending",
  serviceHandoffState: "locked",
  currentStep: "add_first_lead",
  focusKind: "lead_intake",
  focusKey: null,
  evaluationComplete: true,
};

describe("managed Sales first-use panel", () => {
  it("guides a ready operator to real manual intake while website provisioning remains parallel", () => {
    const html = renderToStaticMarkup(<ManagedSalesFirstUsePanel readiness={initial} />);
    for (const text of [
      "Managed Sales launch path",
      "0 of 7",
      "Sales scope active",
      "Eligible owner available",
      "Manual Lead intake ready",
      "Website intake awaits platform provisioning",
      "Add the first Lead",
    ]) expect(html).toContain(text);
    expect(html).toContain('href="#new-managed-lead"');
    expect(html).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/iu);
  });

  it("uses an opaque exact Lead destination for the next evidence step", () => {
    const html = renderToStaticMarkup(<ManagedSalesFirstUsePanel readiness={{
      ...initial,
      trustedIntakeState: "configured",
      leadReceivedState: "complete",
      currentStep: "record_first_contact",
      focusKind: "lead",
      focusKey: KEY,
    }} />);
    expect(html).toContain("Trusted website intake configured");
    expect(html).toContain("Record the first contact");
    expect(html).toContain(`href="/managed-leads/${KEY}"`);
    expect(html).not.toContain("organization_id");
  });

  it("shows the exact Opportunity while preserving a later Service Delivery blocker", () => {
    const html = renderToStaticMarkup(<ManagedSalesFirstUsePanel readiness={{
      ...initial,
      leadReceivedState: "complete",
      contactRecordedState: "complete",
      qualificationState: "complete",
      opportunityConversionState: "complete",
      clientLinkageState: "complete",
      onboardingDecisionState: "complete",
      serviceHandoffState: "pending",
      currentStep: "complete_first_service_handoff",
      focusKind: "opportunity",
      focusKey: KEY,
    }} />);
    expect(html).toContain("Complete the first Service handoff");
    expect(html).toContain("needs Service Delivery scope");
    expect(html).toContain(`href="/sales-opportunities/${KEY}"`);
  });

  it("treats a no-onboarding or existing-Service outcome as complete without a false blocker", () => {
    const html = renderToStaticMarkup(<ManagedSalesFirstUsePanel readiness={{
      ...initial,
      trustedIntakeState: "configured",
      serviceDeliveryScopeState: "active",
      leadReceivedState: "complete",
      contactRecordedState: "complete",
      qualificationState: "complete",
      opportunityConversionState: "complete",
      clientLinkageState: "complete",
      onboardingDecisionState: "complete",
      serviceHandoffState: "not_applicable",
      currentStep: "complete",
      focusKind: null,
    }} />);
    expect(html).toContain("7 of 7");
    expect(html).toContain("Not needed for the accepted outcome");
    expect(html).toContain("Managed Sales is in motion");
    expect(html).not.toContain("Open Opportunity");
  });
});
