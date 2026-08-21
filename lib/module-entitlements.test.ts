import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({ getCurrentContext: vi.fn() }));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("react", async (importOriginal) => ({
  ...(await importOriginal<typeof import("react")>()),
  cache: <T extends (...args: never[]) => unknown>(value: T) => value,
}));

import { loadWorkspaceModuleAccess, ModuleAccessError } from "./module-entitlements";

const organizationId = "10000000-0000-4000-8000-000000000001";

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.getCurrentContext.mockResolvedValue({ organizationId, supabase: { rpc } });
  return rpc;
}

beforeEach(() => vi.clearAllMocks());

describe("selected Organization module access", () => {
  it.each([
    [true, true], [true, false], [false, true], [false, false],
  ])("accepts the exact boolean projection (%s, %s)", async (clientOperations, directMail) => {
    const rpc = context([{
      client_operations_enabled: clientOperations,
      direct_mail_enabled: directMail,
    }]);
    await expect(loadWorkspaceModuleAccess()).resolves.toEqual({
      clientOperations,
      directMail,
    });
    expect(rpc).toHaveBeenCalledWith("get_selected_organization_module_access", {
      p_org_id: organizationId,
    });
  });

  it.each([
    null,
    [],
    [
      { client_operations_enabled: true, direct_mail_enabled: true },
      { client_operations_enabled: true, direct_mail_enabled: true },
    ],
    [{ client_operations_enabled: "true", direct_mail_enabled: true }],
    [{ client_operations_enabled: true, direct_mail_enabled: "true" }],
    [{ client_operations_enabled: true }],
    [{ client_operations_enabled: true, direct_mail_enabled: true, organization_id: organizationId }],
    [{}],
  ])("fails closed for malformed authority payload %#", async (data) => {
    context(data);
    await expect(loadWorkspaceModuleAccess()).rejects.toBeInstanceOf(ModuleAccessError);
  });

  it("redacts database failures", async () => {
    context(null, { message: "secret internal module table failure" });
    const error = await loadWorkspaceModuleAccess().catch((value) => value);
    expect(error).toBeInstanceOf(ModuleAccessError);
    expect(String(error)).not.toContain("secret");
  });
});
