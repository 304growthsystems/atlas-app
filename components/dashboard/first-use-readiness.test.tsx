import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { FirstUseReadiness } from "@/lib/first-use-readiness";
import { FirstUseReadinessPanel } from "./first-use-readiness";

function render(readiness: FirstUseReadiness): string {
  return renderToStaticMarkup(<FirstUseReadinessPanel readiness={readiness} />);
}

describe("first-use readiness panel", () => {
  it("shows only missing detailed steps with reasons, authority, destinations, and blockers", () => {
    const html = render({
      setupState: "action_required",
      projection: "detailed",
      timezoneState: "confirmed",
      hasActiveService: true,
      hasActiveClient: true,
      hasActiveClientService: false,
      hasActiveObligation: false,
    });

    expect(html).toContain("3 of 5 configured");
    expect(html).toContain("Assign and activate a Service for a Client");
    expect(html).toContain("Establish the first actionable Service Obligation");
    expect(html).toContain("Who can resolve: Owner or Administrator");
    expect(html).toContain('href="/clients"');
    expect(html).toContain("Blocker: Activate a Client Service");
    expect(html).not.toContain("Confirm the Organization timezone");
    expect(html).not.toContain("Create or activate the first Service");
  });

  it("uses a focused timezone destination and identifies invalid configuration", () => {
    const html = render({
      setupState: "action_required",
      projection: "detailed",
      timezoneState: "invalid",
      hasActiveService: false,
      hasActiveClient: false,
      hasActiveClientService: false,
      hasActiveObligation: false,
    });
    expect(html).toContain("Correct and confirm the Organization timezone");
    expect(html).toContain('href="/organizations/settings#timezone"');
    expect(html).toContain("not a valid IANA timezone");
  });

  it("collapses completed detailed readiness without ceremonial checkmarks", () => {
    const html = render({
      setupState: "operational",
      projection: "detailed",
      timezoneState: "confirmed",
      hasActiveService: true,
      hasActiveClient: true,
      hasActiveClientService: true,
      hasActiveObligation: true,
    });
    expect(html).toContain("Pilot foundation configured");
    expect(html).toContain("factual setup evidence");
    expect(html).not.toContain("5 of 5");
    expect(html).not.toContain("Create the first Client");
  });

  it("keeps coarse internal projection free of cross-domain facts and destinations", () => {
    const html = render({
      setupState: "administrator_required",
      projection: "coarse",
      timezoneState: null,
      hasActiveService: null,
      hasActiveClient: null,
      hasActiveClientService: null,
      hasActiveObligation: null,
    });
    expect(html).toContain("Workspace setup needs administrator attention");
    expect(html).toContain("outside your role&#x27;s visibility");
    expect(html).not.toContain("Service Obligation");
    expect(html).not.toContain("href=");
  });

  it("does not render identifiers from any readiness projection", () => {
    const html = render({
      setupState: "administrator_required",
      projection: "coarse",
      timezoneState: null,
      hasActiveService: null,
      hasActiveClient: null,
      hasActiveClientService: null,
      hasActiveObligation: null,
    }).replace(/<[^>]+>/g, " ");
    expect(html).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);
  });
});
