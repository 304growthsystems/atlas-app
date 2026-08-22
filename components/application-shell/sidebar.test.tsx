// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@/app/actions", () => ({ signout: vi.fn() }));
vi.mock("@/app/managed-service-actions", () => ({
  returnToProviderWorkspace: vi.fn(),
}));
vi.mock("./sidebar-navigation", () => ({
  SidebarNavigation: ({
    managedContext,
    moduleAccess,
    role,
  }: {
    managedContext: { providerName: string } | null;
    moduleAccess: { clientOperations: boolean; directMail: boolean };
    role: string;
  }) => <nav>{role}:{String(moduleAccess.clientOperations)}:{managedContext?.providerName ?? "direct"}</nav>,
}));

import { Sidebar } from "./sidebar";

afterEach(cleanup);

describe("Sidebar selected Organization context", () => {
  it("shows the role-safe name and fixed selector destination", () => {
    render(<Sidebar
      managedContext={null}
      moduleAccess={{ clientOperations: true, directMail: true }}
      organizationName="304 Growth Systems"
      role="owner"
    />);

    expect(screen.getByRole("region", { name: "Selected organization" }).textContent)
      .toContain("304 Growth Systems");
    expect(screen.getByRole("link", { name: "Switch organization" }).getAttribute("href"))
      .toBe("/organizations/select");
  });

  it("does not turn the selected presentation name into navigation authority", () => {
    render(<Sidebar
      managedContext={null}
      moduleAccess={{ clientOperations: false, directMail: false }}
      organizationName="Organization"
      role="finance"
    />);

    expect(screen.getByText("Organization")).toBeTruthy();
    expect(document.body.innerHTML).not.toContain("organizationKey");
    expect(document.body.innerHTML).not.toContain("organizationId");
    expect(screen.getByText("Operations Workspace")).toBeTruthy();
    expect(screen.queryByText("Campaign Operating System")).toBeNull();
  });

  it("distinguishes managed client context and provides the provider return action", () => {
    render(<Sidebar
      managedContext={{
        providerName: "304 Growth Systems",
        clientName: "Acme Dental",
        effectiveRole: "sales_manager",
        scopes: ["client_core"],
      }}
      moduleAccess={{ clientOperations: false, directMail: false }}
      organizationName="Acme Dental"
      role="sales_manager"
    />);

    expect(screen.getByRole("region", { name: "Selected organization" }).textContent)
      .toContain("Acme Dental");
    expect(screen.getByText("Managed client workspace")).toBeTruthy();
    expect(screen.getByText("Operating via 304 Growth Systems as sales manager")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Return to provider workspace" })).toBeTruthy();
    expect(screen.queryByRole("link", { name: "Switch organization" })).toBeNull();
    expect(screen.getByRole("navigation").textContent)
      .toContain("sales_manager:false:304 Growth Systems");
    expect(document.body.innerHTML).not.toMatch(/organizationId|membershipId|operationId|msp1_/i);
  });
});
