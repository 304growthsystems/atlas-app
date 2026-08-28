import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import { loadManagedClientProvisioningWorkspace, ManagedClientProvisioningQueryError } from "./managed-client-provisioning";

const key = (letter: string) => `mcp1_${letter.repeat(64)}`;

describe("managed Client provisioning projection", () => {
  it("parses exact identifier-free context and opaque candidates", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: [{ provider_name: "304 Growth Systems" }], error: null })
      .mockResolvedValueOnce({ data: [{ organization_key: key("a"), organization_name: "Pilot Client" }], error: null })
      .mockResolvedValueOnce({ data: [{ operator_key: key("b"), operator_name: "Casey Operator", provider_role: "owner" }], error: null });
    await expect(loadManagedClientProvisioningWorkspace({ rpc })).resolves.toEqual({
      providerName: "304 Growth Systems",
      organizations: [{ key: key("a"), name: "Pilot Client" }],
      operators: [{ key: key("b"), name: "Casey Operator", role: "owner" }],
    });
  });

  it("returns null when the actor lacks the explicit platform capability", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: null, error: { message: "NOT_AUTHORIZED" } });
    await expect(loadManagedClientProvisioningWorkspace({ rpc })).resolves.toBeNull();
  });

  it.each([
    ["extra context field", [{ provider_name: "Provider", id: "private" }], [], []],
    ["raw Organization key", [{ provider_name: "Provider" }], [{ organization_key: "uuid", organization_name: "Client" }], []],
    ["extra operator field", [{ provider_name: "Provider" }], [], [{ operator_key: key("a"), operator_name: "Op", provider_role: "owner", user_id: "private" }]],
    ["oversized rows", [{ provider_name: "Provider" }], Array.from({ length: 201 }, () => ({ organization_key: key("a"), organization_name: "Client" })), []],
  ])("fails closed for %s", async (_, context, organizations, operators) => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: context, error: null })
      .mockResolvedValueOnce({ data: organizations, error: null })
      .mockResolvedValueOnce({ data: operators, error: null });
    await expect(loadManagedClientProvisioningWorkspace({ rpc }))
      .rejects.toBeInstanceOf(ManagedClientProvisioningQueryError);
  });

  it("coarsens unsafe display values without leaking them", async () => {
    const uuid = "70000000-0000-4000-8000-000000000001";
    const rpc = vi.fn()
      .mockResolvedValueOnce({ data: [{ provider_name: `<script>${uuid}` }], error: null })
      .mockResolvedValueOnce({ data: [{ organization_key: key("a"), organization_name: "owner@example.com" }], error: null })
      .mockResolvedValueOnce({ data: [{ operator_key: key("b"), operator_name: uuid, provider_role: "owner" }], error: null });
    const result = await loadManagedClientProvisioningWorkspace({ rpc });
    expect(result).toEqual({
      providerName: "Service provider",
      organizations: [{ key: key("a"), name: "Eligible Organization 1" }],
      operators: [{ key: key("b"), name: "Provider operator 1", role: "owner" }],
    });
    expect(JSON.stringify(result)).not.toContain(uuid);
    expect(JSON.stringify(result)).not.toContain("@");
  });
});
