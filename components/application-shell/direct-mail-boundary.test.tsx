import { describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  loadWorkspaceModuleAccess: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import { DirectMailBoundary } from "./direct-mail-boundary";

describe("private Direct Mail route boundary", () => {
  it("renders an entitled selected Organization", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: true,
      directMail: true,
    });
    const child = <div>Direct Mail workspace</div>;
    await expect(DirectMailBoundary({ children: child })).resolves.toBe(child);
  });

  it("coarsens disabled Direct Mail to not found", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({
      clientOperations: true,
      directMail: false,
    });
    await expect(DirectMailBoundary({ children: <div>Private</div> }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledOnce();
  });
});
