import { describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  loadWorkspaceModuleAccess: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("@/components/application-shell/application-shell", () => ({
  ApplicationShell: (props: {
    children: React.ReactNode;
    managedContext: unknown;
    moduleAccess: { clientOperations: boolean; directMail: boolean };
    organizationName: string;
    role: string;
  }) => <div data-shell={JSON.stringify({
    managedContext: props.managedContext,
    moduleAccess: props.moduleAccess,
    organizationName: props.organizationName,
    role: props.role,
  })}>{props.children}</div>,
}));

import WorkspaceLayout from "./layout";

describe("workspace module authority composition", () => {
  it("passes selected Organization authority to the shell without browser identifiers", async () => {
    const supabase = { rpc: vi.fn() };
    mocks.getCurrentContext.mockResolvedValueOnce({
      supabase,
      membership: {
        role: "owner",
        organizations: { name: "Atlas Test Organization" },
      },
    });
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: false,
      directMail: false,
    });
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce(null);

    const result = await WorkspaceLayout({ children: <span>Workspace</span> });
    expect(result.props.moduleAccess).toEqual({ clientOperations: false, directMail: false });
    expect(result.props.managedContext).toBeNull();
    expect(result.props.organizationName).toBe("Atlas Test Organization");
    expect(mocks.loadCurrentManagedServiceContext).toHaveBeenCalledWith(supabase);
    expect(JSON.stringify(result.props)).not.toContain("organizationId");
  });

  it("passes a bounded managed context separately from direct selected-Organization authority", async () => {
    const supabase = { rpc: vi.fn() };
    const managedContext = {
      providerName: "304 Growth Systems",
      clientName: "Acme Dental",
      effectiveRole: "administrator",
      scopes: ["client_core", "service_delivery"],
    };
    mocks.getCurrentContext.mockResolvedValueOnce({
      supabase,
      membership: {
        role: "administrator",
        organizations: { name: "Acme Dental" },
      },
    });
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: true,
      directMail: false,
    });
    mocks.loadCurrentManagedServiceContext.mockResolvedValueOnce(managedContext);

    const result = await WorkspaceLayout({ children: <span>Managed workspace</span> });
    expect(result.props.managedContext).toEqual(managedContext);
    expect(result.props.organizationName).toBe("Acme Dental");
    expect(result.props.role).toBe("administrator");
    expect(JSON.stringify(result.props)).not.toMatch(/organizationId|membershipId|msp1_/i);
  });
});
