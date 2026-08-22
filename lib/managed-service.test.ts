import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  loadCurrentManagedServiceContext,
  loadManagedOperatorAssignments,
  loadManagedOperatorCandidates,
  loadManagedRelationships,
  ManagedServiceQueryError,
  managedScopeLabel,
} from "./managed-service";

const managedKey = (value: string) => `msp1_${value.repeat(64)}`;

function rpcClient(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  return { client: { rpc }, rpc };
}

describe("managed-service projections", () => {
  beforeEach(() => vi.clearAllMocks());

  it("parses the exact current managed context and normalizes safe names with NFKC", async () => {
    const { client, rpc } = rpcClient([{
      provider_name: "  ３０４ Growth Systems  ",
      client_name: "  Acme　Dental  ",
      effective_role: "administrator",
      scopes: ["client_core", "service_delivery"],
    }]);

    await expect(loadCurrentManagedServiceContext(client)).resolves.toEqual({
      providerName: "304 Growth Systems",
      clientName: "Acme Dental",
      effectiveRole: "administrator",
      scopes: ["client_core", "service_delivery"],
    });
    expect(rpc).toHaveBeenCalledWith("get_current_managed_service_context");
  });

  it("returns null only for the exact empty current-context projection", async () => {
    const { client } = rpcClient([]);
    await expect(loadCurrentManagedServiceContext(client)).resolves.toBeNull();
  });

  it.each([
    ["provider UUID", "20000000-0000-4000-8000-000000000001", "Service provider"],
    ["client opaque token", managedKey("a"), "Managed client"],
    ["email-shaped name", "owner@example.com", "Managed client"],
    ["unsafe markup", "<Acme>", "Managed client"],
    ["format character", "Acme\u200bDental", "Managed client"],
  ])("redacts an unsafe %s from presentation", async (_, unsafeName, fallback) => {
    const { client } = rpcClient([{
      provider_name: fallback === "Service provider" ? unsafeName : "Safe Provider",
      client_name: fallback === "Managed client" ? unsafeName : "Safe Client",
      effective_role: "finance",
      scopes: ["financial_read"],
    }]);

    const result = await loadCurrentManagedServiceContext(client);
    expect(result).not.toBeNull();
    expect(fallback === "Service provider" ? result?.providerName : result?.clientName)
      .toBe(fallback);
    expect(JSON.stringify(result)).not.toContain(unsafeName);
  });

  it("parses relationship rows with exact DTO keys and safe fallback labels", async () => {
    const rpc = vi.fn(async (name: string) => ({ data: name === "get_provider_managed_relationships" ? [{
      relationship_key: managedKey("a"),
      client_name: "Client Alpha",
      relationship_status: "active",
      relationship_version: 3,
      scopes: ["client_core", "reporting"],
    }] : [{
      relationship_key: managedKey("b"),
      provider_name: "relationship_id=private",
      relationship_status: "revoked",
      relationship_version: 4,
      scopes: [],
    }], error: null }));
    const client = { rpc };

    await expect(loadManagedRelationships(client)).resolves.toEqual([{
      perspective: "provider",
      relationshipKey: managedKey("a"),
      counterpartName: "Client Alpha",
      status: "active",
      version: 3,
      scopes: ["client_core", "reporting"],
    }, {
      perspective: "client",
      relationshipKey: managedKey("b"),
      counterpartName: "Organization 2",
      status: "revoked",
      version: 4,
      scopes: [],
    }]);
    expect(rpc).toHaveBeenCalledWith("get_provider_managed_relationships");
    expect(rpc).toHaveBeenCalledWith("get_client_managed_relationships");
  });

  it("uses relationship-bound keys for candidate and assignment RPCs", async () => {
    const relationshipKey = managedKey("a");
    const candidateResult = rpcClient([{
      operator_key: managedKey("b"),
      operator_name: "Pat Operator",
      provider_role: "administrator",
    }]);
    const assignmentResult = rpcClient([{
      assignment_key: managedKey("c"),
      operator_name: "Pat Operator",
      effective_role: "sales_manager",
      scopes: ["client_core", "sales"],
      assignment_status: "active",
      assignment_version: 2,
    }]);

    await expect(loadManagedOperatorCandidates(candidateResult.client, relationshipKey))
      .resolves.toEqual([{
        operatorKey: managedKey("b"),
        displayName: "Pat Operator",
        providerRole: "administrator",
      }]);
    expect(candidateResult.rpc).toHaveBeenCalledWith(
      "get_provider_managed_operator_candidates",
      { p_relationship_key: relationshipKey },
    );

    await expect(loadManagedOperatorAssignments(assignmentResult.client, relationshipKey))
      .resolves.toEqual([{
        assignmentKey: managedKey("c"),
        displayName: "Pat Operator",
        effectiveRole: "sales_manager",
        scopes: ["client_core", "sales"],
        status: "active",
        version: 2,
      }]);
    expect(assignmentResult.rpc).toHaveBeenCalledWith(
      "get_provider_managed_operator_assignments",
      { p_relationship_key: relationshipKey },
    );
  });

  it.each([
    ["extra context field", [{
      provider_name: "Provider", client_name: "Client", effective_role: "administrator",
      scopes: ["client_core"], organization_id: "private",
    }], loadCurrentManagedServiceContext],
    ["unknown scope", [{
      provider_name: "Provider", client_name: "Client", effective_role: "administrator",
      scopes: ["client_core", "direct_mail"],
    }], loadCurrentManagedServiceContext],
    ["duplicate scope", [{
      provider_name: "Provider", client_name: "Client", effective_role: "administrator",
      scopes: ["client_core", "client_core"],
    }], loadCurrentManagedServiceContext],
    ["authority-expanded relationship", [{
      perspective: "provider", relationship_key: managedKey("a"), counterpart_name: "Client",
      relationship_status: "active", relationship_version: 1, scopes: [], can_manage: true,
    }], loadManagedRelationships],
    ["invalid relationship version", [{
      perspective: "provider", relationship_key: managedKey("a"), counterpart_name: "Client",
      relationship_status: "active", relationship_version: 0, scopes: [],
    }], loadManagedRelationships],
  ] as const)("fails closed for %s", async (_, data, loader) => {
    const { client } = rpcClient(data);
    await expect(loader(client)).rejects.toBeInstanceOf(ManagedServiceQueryError);
  });

  it("rejects malformed opaque inputs before an operator RPC", async () => {
    const { client, rpc } = rpcClient([]);
    await expect(loadManagedOperatorCandidates(client, "msp1_NOT_SAFE"))
      .rejects.toBeInstanceOf(ManagedServiceQueryError);
    await expect(loadManagedOperatorAssignments(client, managedKey("A")))
      .rejects.toBeInstanceOf(ManagedServiceQueryError);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("contains RPC failures, oversized collections, and accessor-bearing rows", async () => {
    const failed = rpcClient([], { message: "private SQL detail" });
    await expect(loadManagedRelationships(failed.client))
      .rejects.toBeInstanceOf(ManagedServiceQueryError);

    const oversized = rpcClient(Array.from({ length: 201 }, () => ({})));
    await expect(loadManagedRelationships(oversized.client))
      .rejects.toBeInstanceOf(ManagedServiceQueryError);

    const accessor = {
      provider_name: "Provider",
      client_name: "Client",
      effective_role: "administrator",
      scopes: ["client_core"],
    };
    Object.defineProperty(accessor, "provider_name", {
      enumerable: true,
      get: () => "Unsafe Provider",
    });
    const hostile = rpcClient([accessor]);
    await expect(loadCurrentManagedServiceContext(hostile.client))
      .rejects.toBeInstanceOf(ManagedServiceQueryError);
  });

  it("provides bounded business labels for every accepted scope", () => {
    expect([
      "client_core", "sales", "service_delivery", "client_requests", "reporting",
      "financial_read",
    ].map((scope) => managedScopeLabel(scope as Parameters<typeof managedScopeLabel>[0])))
      .toEqual([
        "Client Core", "Sales and Opportunities", "Service Delivery", "Client Requests",
        "Reporting", "Financial read access",
      ]);
  });
});
