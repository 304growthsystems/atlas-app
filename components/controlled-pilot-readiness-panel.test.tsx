import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import { ControlledPilotReadinessPanel } from "./controlled-pilot-readiness-panel";

const readiness = [{
  key: `cpr1_${"a".repeat(64)}`,
  organizationName: "Fictional Pilot Client",
  localPilotState: "blocked" as const,
  hostedPreviewState: "not_established" as const,
  productionState: "configuration_incomplete" as const,
  facts: [
    { code: "organization", label: "Organization and timezone", state: "ready" as const, detail: "Active with a confirmed IANA timezone.", resolver: "Platform operator", destination: "/managed-clients" },
    { code: "owner_access", label: "Initial Owner access", state: "blocked" as const, detail: "Issue the prepared Owner invitation.", resolver: "Client owner", destination: "/managed-clients" },
    { code: "reporting", label: "Client Service Reporting", state: "not_required" as const, detail: "Not required by selected modules.", resolver: "Provider administrator", destination: "/managed-portfolio" },
  ],
}];

describe("ControlledPilotReadinessPanel", () => {
  it("shows honest levels, blockers, resolver, and repair destination", () => {
    const html = renderToStaticMarkup(<ControlledPilotReadinessPanel readiness={readiness} />);
    const text = html.replace(/<[^>]+>/g, " ");
    expect(text).toContain("Local pilot blocked");
    expect(text).toContain("Hosted preview not established");
    expect(text).toContain("Production configuration incomplete");
    expect(text).toContain("Resolver: Client owner");
    expect(text).toContain("Not required");
    expect(html).toContain('href="/managed-clients"');
    expect(html).not.toContain(readiness[0].key);
    expect(html).not.toMatch(/organization_id|membership_id|operation_id/i);
  });

  it("shows the derived empty state without claiming readiness", () => {
    const html = renderToStaticMarkup(<ControlledPilotReadinessPanel readiness={[]} />);
    expect(html).toContain("No provisioned managed Client");
    expect(html).not.toContain("Local pilot ready");
  });
});
