import { describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  loadWorkspaceModuleAccess: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientServicesLayout from "./layout";

describe("Client Service route boundary", () => {
  it("renders nested Service routes when enabled", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValue({
      clientOperations: true,
      directMail: false,
    });
    const child = <div>Service workspace</div>;
    await expect(ClientServicesLayout({ children: child })).resolves.toBe(child);
  });

  it("coarsens forged disabled Service URLs to not found", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValue({
      clientOperations: false,
      directMail: true,
    });
    await expect(ClientServicesLayout({ children: <div /> }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledOnce();
  });
});
