import { describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  loadWorkspaceModuleAccess: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientsLayout from "./layout";

describe("Client Operations route entitlement", () => {
  it("renders the route tree when the selected Organization is entitled", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({ clientOperations: true, directMail: false });
    const child = <div>Client workspace</div>;
    await expect(ClientsLayout({ children: child })).resolves.toBe(child);
    expect(mocks.notFound).not.toHaveBeenCalled();
  });

  it("coarsens a disabled entitlement to not found before rendering children", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({ clientOperations: false, directMail: true });
    await expect(ClientsLayout({ children: <div>Client workspace</div> }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledOnce();
  });
});
