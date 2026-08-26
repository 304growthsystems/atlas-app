import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { ClientHomeEvaluation, ClientHomeItem } from "@/lib/client-home";
import { ClientHome } from "./client-home";

const items: ClientHomeItem[] = [{
  section: "needs_attention", reason: "client_request_waiting",
  clientName: "Acme Dental", serviceName: null,
  headline: "Approve the updated homepage.",
  detail: "Please respond through the agreed Client Request channel.",
  relevantOn: "2028-08-23", operatorSummary: null, operatorPriorities: null,
  destination: { kind: "client_request", key: `msp1_${"a".repeat(64)}` },
}, {
  section: "new_business", reason: "won_opportunity",
  clientName: "Acme Dental", serviceName: null,
  headline: "New business was recently won",
  detail: "1 Opportunity reached WON in the last 30 days.",
  relevantOn: null, operatorSummary: null, operatorPriorities: null,
  destination: null,
}, {
  section: "new_services", reason: "service_activated",
  clientName: "Acme Dental", serviceName: "Website Care",
  headline: "Website Care is now active.",
  detail: "First delivery work has begun.",
  relevantOn: "2028-08-22", operatorSummary: null, operatorPriorities: null,
  destination: null,
}, {
  section: "latest_report", reason: "finalized_service_report",
  clientName: "Acme Dental", serviceName: "Website Care",
  headline: "Your latest finalized Service report is ready.",
  detail: "This is an immutable finalized report snapshot.",
  relevantOn: "2028-08-22", operatorSummary: "Delivery stayed on schedule.",
  operatorPriorities: "Review the next campaign brief.",
  destination: { kind: "service_report", key: `msp1_${"b".repeat(64)}` },
}];
const complete: ClientHomeEvaluation = {
  organizationTimezone: "America/New_York", evaluatedSourceCount: 4,
  isTruncated: false, evaluationComplete: true,
  salesState: "complete", onboardingState: "complete", requestState: "complete",
  deliveryState: "complete", reportState: "complete",
};

describe("Client Home presentation", () => {
  it("renders all plain-language sections and finalized report narrative responsively", () => {
    const html = renderToStaticMarkup(<ClientHome items={items} evaluation={complete} />);
    for (const text of ["Needs your attention", "What 304 is working on", "Recently completed",
      "New business", "New Services", "Latest Service report", "Evidence status",
      "Available", "New business was recently won", "Website Care is now active.",
      "Approve the updated homepage.", "Delivery stayed on schedule.",
      "Review the next campaign brief.", "Aug 23, 2028", "Respond to Request",
      "Open finalized report", "View report history"]) expect(html).toContain(text);
    expect(html).toContain(`/client-requests/msp1_${"a".repeat(64)}`);
    expect(html).toContain(`/client-service-reports?report=msp1_${"b".repeat(64)}`);
    expect(html).toContain("sm:flex-row");
    expect(html).toContain("lg:grid-cols-2");
    expect(html).not.toContain("No all-clear conclusion");
  });

  it("does not add a decorative destination when no authoritative locator exists", () => {
    const html = renderToStaticMarkup(<ClientHome items={[{
      ...items[0], reason: "scheduled_service", section: "provider_work", destination: null,
    }]} evaluation={complete} />);
    expect(html).not.toContain("Respond to Request");
    expect(html).not.toContain("href=\"/client-requests/");
  });

  it("withholds empty and healthy claims when timezone evaluation is incomplete", () => {
    const html = renderToStaticMarkup(<ClientHome items={[]} evaluation={{
      organizationTimezone: null, evaluatedSourceCount: 0,
      isTruncated: false, evaluationComplete: false,
      salesState: "non_applicable", onboardingState: "non_applicable",
      requestState: "unavailable", deliveryState: "non_applicable",
      reportState: "non_applicable",
    }} />);
    expect(html).toContain("Some source evidence is partial or unavailable");
    expect(html).toContain("Unavailable");
    expect(html).toContain("No all-clear conclusion is shown");
    expect(html).not.toContain("No items are currently shown");
    expect(html).not.toContain("view is complete");
  });

  it("states truncation without leaking internal identifiers or vocabulary", () => {
    const html = renderToStaticMarkup(<ClientHome items={items.slice(0, 1)} evaluation={{
      ...complete, evaluatedSourceCount: 80, isTruncated: true, evaluationComplete: false,
      salesState: "truncated", onboardingState: "truncated",
      requestState: "truncated", deliveryState: "truncated", reportState: "truncated",
    }} />);
    expect(html).toContain("shows 1 of 80 supported items");
    for (const forbidden of ["organization_id", "membership_id", "Task", "Direct Mail",
      "00000000-0000-4000-8000-000000000000"]) expect(html).not.toContain(forbidden);
  });
});
