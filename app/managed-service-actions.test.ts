import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  redirect: vi.fn((path: string) => { throw new Error(`NEXT_REDIRECT:${path}`); }),
  revalidatePath: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import {
  assignManagedServiceOperator,
  enterManagedClient,
  returnToProviderWorkspace,
  revokeManagedServiceOperator,
  revokeManagedServiceRelationship,
} from "./managed-service-actions";

const operationId = "70000000-0000-4000-8000-000000000001";
const letterOperationId = "aaaaaaaa-0000-4000-8000-000000000001";
const relationshipKey = `msp1_${"a".repeat(64)}`;
const operatorKey = `msp1_${"b".repeat(64)}`;
const assignmentKey = `msp1_${"c".repeat(64)}`;

function arrange(data: unknown = null, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

function assignmentForm() {
  const formData = new FormData();
  formData.set("operatorIndex", "0");
  formData.set("effectiveRole", "sales_manager");
  formData.append("scope", "client_core");
  formData.append("scope", "sales");
  return formData;
}

describe("managed-service server actions", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.spyOn(console, "error").mockImplementation(() => undefined);
  });

  it("enters only an opaque managed client through the authoritative RPC", async () => {
    const rpc = arrange(true);
    const formData = new FormData();
    formData.set("managedOrganizationKey", relationshipKey);

    await expect(enterManagedClient({}, formData))
      .rejects.toThrow("NEXT_REDIRECT:/dashboard");
    expect(rpc).toHaveBeenCalledWith("set_active_managed_organization_by_key", {
      p_assignment_key: relationshipKey,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it.each(["", "msp1_NOT_VALID", operationId, `msp1_${"A".repeat(64)}`])(
    "rejects malformed managed selection %s before creating a client",
    async (value) => {
      const formData = new FormData();
      formData.set("managedOrganizationKey", value);
      await expect(enterManagedClient({}, formData)).resolves.toEqual({
        message: "Select a valid managed client.",
      });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );

  it("returns to the provider workspace through the no-argument RPC", async () => {
    const rpc = arrange(true);
    await expect(returnToProviderWorkspace())
      .rejects.toThrow("NEXT_REDIRECT:/managed-clients");
    expect(rpc).toHaveBeenCalledWith("return_to_managed_service_provider", {});
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/", "layout");
  });

  it("falls back to the safe Organization selector when provider return fails", async () => {
    arrange(false, { message: "private relationship_id detail" });
    await expect(returnToProviderWorkspace())
      .rejects.toThrow("NEXT_REDIRECT:/organizations/select");
    expect(mocks.redirect).toHaveBeenCalledTimes(1);
  });

  it("assigns an operator with exact relationship-bound arguments", async () => {
    const rpc = arrange({ replayed: false });
    await expect(assignManagedServiceOperator(
      operationId,
      relationshipKey,
      4,
      [operatorKey],
      {},
      assignmentForm(),
    )).resolves.toEqual({ success: true, message: "Operator access was assigned." });

    expect(rpc).toHaveBeenCalledWith("assign_managed_service_operator", {
      p_relationship_key: relationshipKey,
      p_operator_key: operatorKey,
      p_effective_role: "sales_manager",
      p_scopes: ["client_core", "sales"],
      p_expected_version: 4,
      p_operation_id: operationId,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/managed-clients");
  });

  it.each([
    ["invalid operation", "NOT_A_UUID", relationshipKey, 1, assignmentForm()],
    ["uppercase operation", letterOperationId.toUpperCase(), relationshipKey, 1, assignmentForm()],
    ["invalid relationship", operationId, "msp1_bad", 1, assignmentForm()],
    ["stale local version", operationId, relationshipKey, 0, assignmentForm()],
    ["non-integer version", operationId, relationshipKey, 1.5, assignmentForm()],
    ["missing operator", operationId, relationshipKey, 1, (() => {
      const formData = assignmentForm(); formData.delete("operatorIndex"); return formData;
    })()],
    ["owner escalation", operationId, relationshipKey, 1, (() => {
      const formData = assignmentForm(); formData.set("effectiveRole", "owner"); return formData;
    })()],
    ["unknown scope", operationId, relationshipKey, 1, (() => {
      const formData = assignmentForm(); formData.append("scope", "direct_mail"); return formData;
    })()],
    ["duplicate scope", operationId, relationshipKey, 1, (() => {
      const formData = assignmentForm(); formData.append("scope", "client_core"); return formData;
    })()],
  ] as const)("rejects %s without making an RPC", async (_, op, relationship, version, formData) => {
    await expect(assignManagedServiceOperator(
      op,
      relationship,
      version,
      [operatorKey],
      {},
      formData,
    )).resolves.toEqual({ message: "Review the operator assignment details." });
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it("revokes operator access with exact stale-safe and replay-safe arguments", async () => {
    const rpc = arrange({ replayed: true });
    await expect(revokeManagedServiceOperator(
      operationId,
      assignmentKey,
      3,
      {},
      new FormData(),
    )).resolves.toEqual({ success: true, message: "Operator access was revoked." });
    expect(rpc).toHaveBeenCalledWith("revoke_managed_service_operator", {
      p_assignment_key: assignmentKey,
      p_expected_version: 3,
      p_operation_id: operationId,
    });
  });

  it("revokes a relationship with exact stale-safe and replay-safe arguments", async () => {
    const rpc = arrange({ replayed: true });
    await expect(revokeManagedServiceRelationship(
      operationId,
      relationshipKey,
      7,
      {},
      new FormData(),
    )).resolves.toEqual({ success: true, message: "Managed-service access was revoked." });
    expect(rpc).toHaveBeenCalledWith("revoke_managed_service_relationship", {
      p_relationship_key: relationshipKey,
      p_expected_version: 7,
      p_operation_id: operationId,
    });
  });

  it.each([
    ["MANAGED_SERVICE_STALE_VERSION", "This managed-service record changed. Refresh and try again."],
    ["MANAGED_SERVICE_OPERATION_CONFLICT", "This action no longer matches the original request. Refresh and try again."],
    ["MANAGED_SERVICE_SCOPE_NOT_PERMITTED", "Choose only scopes granted by this managed-service relationship."],
  ])("maps exact safe error %s", async (message, expected) => {
    arrange(null, { code: "P0001", message });
    await expect(revokeManagedServiceRelationship(
      operationId,
      relationshipKey,
      1,
      {},
      new FormData(),
    )).resolves.toEqual({ message: expected });
  });

  it("redacts near-match, SQL, UUID, operation, and opaque-key details", async () => {
    const privateError = {
      code: "not-safe; SQLSTATE P0001",
      message: `MANAGED_SERVICE_STALE: relationship_id=${relationshipKey} operation_id=${operationId}`,
    };
    arrange(null, privateError);

    const result = await revokeManagedServiceOperator(
      operationId,
      assignmentKey,
      1,
      {},
      new FormData(),
    );
    expect(result).toEqual({
      message: "The managed-service action could not be completed. Refresh and try again.",
    });
    const rendered = JSON.stringify({ result, logs: vi.mocked(console.error).mock.calls });
    expect(rendered).not.toContain(privateError.message);
    expect(rendered).not.toContain(operationId);
    expect(rendered).not.toContain(relationshipKey);
    expect(rendered).not.toContain("relationship_id");
  });

  it("preserves exact replay semantics across a repeated bound operation", async () => {
    const rpc = arrange({ replayed: true });
    const invoke = () => revokeManagedServiceOperator(
      operationId,
      assignmentKey,
      2,
      {},
      new FormData(),
    );

    await expect(Promise.all([invoke(), invoke()])).resolves.toEqual([
      { success: true, message: "Operator access was revoked." },
      { success: true, message: "Operator access was revoked." },
    ]);
    expect(rpc).toHaveBeenCalledTimes(2);
    expect(rpc.mock.calls[0][1]).toEqual(rpc.mock.calls[1][1]);
  });
});
