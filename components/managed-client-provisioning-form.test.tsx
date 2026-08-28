import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));
vi.mock("server-only", () => ({}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("node:crypto", () => ({ randomUUID: () => "70000000-0000-4000-8000-000000000001" }));

import { ManagedClientProvisioningForm } from "./managed-client-provisioning-form";

const workspace = {
  providerName: "304 Growth Systems",
  organizations: [{ key: `mcp1_${"a".repeat(64)}`, name: "Existing Client" }],
  operators: [{ key: `mcp1_${"b".repeat(64)}`, name: "Casey Operator", role: "owner" }],
};

describe("Managed Client provisioning form", () => {
  beforeEach(() => mocks.useActionState.mockReturnValue([{}, vi.fn(), false]));

  it("renders both Organization paths, general modules, assignment controls, and truthful delivery copy", () => {
    const html = renderToStaticMarkup(<ManagedClientProvisioningForm workspace={workspace} />);
    const text = html.replace(/<[^>]+>/g, " ");
    for (const label of [
      "Provision a managed Client", "Create a new Client Organization", "Select an eligible Organization",
      "Atlas Core", "Client Operations / Service Delivery", "Sales", "Client Requests", "Reporting",
      "Casey Operator", "Initial Client Owner email", "Atlas does not send email",
    ]) expect(text).toContain(label);
    expect(text).toContain("Direct Mail is never enabled");
    expect(html).not.toContain(workspace.organizations[0].key);
    expect(html).not.toContain(workspace.operators[0].key);
    expect(html).not.toContain("70000000-0000-4000-8000-000000000001");
  });

  it("locks the atomic workflow while pending", () => {
    mocks.useActionState.mockReturnValue([{}, vi.fn(), true]);
    const html = renderToStaticMarkup(<ManagedClientProvisioningForm workspace={workspace} />);
    expect(html).toContain('<button disabled=""');
    expect(html).toContain("Saving…");
    expect(html).not.toContain("Provision managed Client</button>");
  });

  it("shows a factual blocker and no form when no provider operator is eligible", () => {
    const html = renderToStaticMarkup(<ManagedClientProvisioningForm workspace={{ ...workspace, operators: [] }} />);
    expect(html).toContain("No eligible provider operator is available");
    expect(html).not.toContain("Provision managed Client</button>");
  });
});
