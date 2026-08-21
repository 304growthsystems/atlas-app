// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("@/app/actions", () => ({ signout: vi.fn() }));
vi.mock("./sidebar-navigation", () => ({
  SidebarNavigation: ({
    moduleAccess,
    role,
  }: {
    moduleAccess: { clientOperations: boolean; directMail: boolean };
    role: string;
  }) => <nav>{role}:{String(moduleAccess.clientOperations)}</nav>,
}));

import { Sidebar } from "./sidebar";

afterEach(cleanup);

describe("Sidebar selected Organization context", () => {
  it("shows the role-safe name and fixed selector destination", () => {
    render(<Sidebar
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
});
