import { describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadWorkspaceModuleAccess: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("@/components/application-shell/application-shell", () => ({
  ApplicationShell: (props: {
    children: React.ReactNode;
    moduleAccess: { clientOperations: boolean; directMail: boolean };
    organizationName: string;
    role: string;
  }) => <div data-shell={JSON.stringify({
    moduleAccess: props.moduleAccess,
    organizationName: props.organizationName,
    role: props.role,
  })}>{props.children}</div>,
}));

import WorkspaceLayout from "./layout";

describe("workspace module authority composition", () => {
  it("passes selected Organization authority to the shell without browser identifiers", async () => {
    mocks.getCurrentContext.mockResolvedValueOnce({
      membership: {
        role: "owner",
        organizations: { name: "Atlas Test Organization" },
      },
    });
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: false,
      directMail: false,
    });

    const result = await WorkspaceLayout({ children: <span>Workspace</span> });
    expect(result.props.moduleAccess).toEqual({ clientOperations: false, directMail: false });
    expect(result.props.organizationName).toBe("Atlas Test Organization");
    expect(JSON.stringify(result.props)).not.toContain("organizationId");
  });
});
