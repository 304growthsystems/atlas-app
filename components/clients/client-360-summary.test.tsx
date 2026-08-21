import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import { Client360SummaryPanel } from "./client-360-summary";

describe("Client 360 summary presentation", () => {
  it("shows operational facts with explicit materialization semantics", () => {
    const html = renderToStaticMarkup(<Client360SummaryPanel summary={{
      projection: "operational",
      serviceDeliveryEnabled: true,
      hasPrimaryContact: false,
      hasPrimaryLocation: true,
      currentServiceCount: 2,
      activeServiceCount: 1,
      activeObligationCount: 3,
      openOccurrenceCount: 0,
    }} />);
    expect(html).toContain("Client 360");
    expect(html).toContain("Primary contact needed");
    expect(html).toContain("Tracked open Occurrences");
    expect(html).toContain("A zero is not a complete-health claim");
    expect(html).not.toContain("All work handled");
    expect(html).not.toContain("No attention required");
  });

  it("withholds relationship and delivery facts from the commercial projection", () => {
    const html = renderToStaticMarkup(<Client360SummaryPanel summary={{
      projection: "commercial",
      serviceDeliveryEnabled: true,
      hasPrimaryContact: null,
      hasPrimaryLocation: null,
      currentServiceCount: 2,
      activeServiceCount: 1,
      activeObligationCount: null,
      openOccurrenceCount: null,
    }} />);
    expect(html).toContain("commercial Service facts");
    expect(html).toContain("Relationship and delivery-detail signals are withheld");
    expect(html).not.toContain("Relationship setup");
    expect(html).not.toContain("Active Obligations");
    expect(html).not.toContain("Tracked open Occurrences");
  });

  it("shows Client Core facts without rendering unavailable Service claims", () => {
    const html = renderToStaticMarkup(<Client360SummaryPanel summary={{
      projection: "operational",
      serviceDeliveryEnabled: false,
      hasPrimaryContact: true,
      hasPrimaryLocation: false,
      currentServiceCount: null,
      activeServiceCount: null,
      activeObligationCount: null,
      openOccurrenceCount: null,
    }} />);
    expect(html).toContain("Client Core relationship facts");
    expect(html).toContain("Primary location needed");
    expect(html).toContain("no service health is inferred");
    expect(html).not.toContain("Current Services");
    expect(html).not.toContain("Active Obligations");
  });
});
