import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  assign: vi.fn(),
  context: vi.fn(),
  loadAssignments: vi.fn(),
  loadCandidates: vi.fn(),
  loadPilotReadiness: vi.fn(),
  loadManagedContext: vi.fn(),
  loadInitialAccess: vi.fn(),
  loadProvisioning: vi.fn(),
  loadRelationships: vi.fn(),
  loadTrustedSources: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
  revokeOperator: vi.fn(),
  revokeRelationship: vi.fn(),
  useActionState: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("node:crypto", () => ({
  randomUUID: () => "70000000-0000-4000-8000-000000000001",
}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/managed-service", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/lib/managed-service")>();
  return {
    ...actual,
    loadCurrentManagedServiceContext: mocks.loadManagedContext,
    loadManagedOperatorAssignments: mocks.loadAssignments,
    loadManagedOperatorCandidates: mocks.loadCandidates,
    loadManagedRelationships: mocks.loadRelationships,
  };
});
vi.mock("@/lib/managed-client-provisioning", () => ({
  loadManagedClientProvisioningWorkspace: mocks.loadProvisioning,
}));
vi.mock("@/lib/initial-client-access", () => ({
  loadInitialClientAccessWorkspace: mocks.loadInitialAccess,
}));
vi.mock("@/lib/trusted-website-source-provisioning", () => ({
  loadTrustedWebsiteSourceWorkspace: mocks.loadTrustedSources,
}));
vi.mock("@/lib/controlled-pilot-readiness", () => ({
  loadControlledPilotReadiness: mocks.loadPilotReadiness,
}));
vi.mock("@/components/managed-client-provisioning-form", () => ({
  ManagedClientProvisioningForm: ({ workspace }: { workspace: { providerName: string } }) => (
    <div>Provisioning for {workspace.providerName}</div>
  ),
}));
vi.mock("@/components/initial-client-access-panel", () => ({
  InitialClientAccessPanel: ({ workspace }: { workspace: { candidates: unknown[] } }) => (
    <div>Initial access for {workspace.candidates.length} Clients</div>
  ),
}));
vi.mock("@/components/trusted-website-source-panel", () => ({
  TrustedWebsiteSourcePanel: ({ workspace }: { workspace: { targets: unknown[] } }) => (
    <div>Trusted sources for {workspace.targets.length} targets</div>
  ),
}));
vi.mock("@/components/controlled-pilot-readiness-panel", () => ({
  ControlledPilotReadinessPanel: ({ readiness }: { readiness: unknown[] }) => (
    <div>Pilot readiness for {readiness.length} Clients</div>
  ),
}));
vi.mock("@/app/managed-service-actions", () => ({
  assignManagedServiceOperator: mocks.assign,
  revokeManagedServiceOperator: mocks.revokeOperator,
  revokeManagedServiceRelationship: mocks.revokeRelationship,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ManagedClientsPage from "./page";

const operationId = "70000000-0000-4000-8000-000000000001";
const relationshipKey = `msp1_${"a".repeat(64)}`;
const operatorKey = `msp1_${"b".repeat(64)}`;
const assignmentKey = `msp1_${"c".repeat(64)}`;
const supabase = { rpc: vi.fn() };

const relationship = {
  perspective: "provider" as const,
  relationshipKey,
  counterpartName: "Acme Dental",
  status: "active" as const,
  version: 4,
  scopes: ["client_core", "service_delivery"] as const,
};

beforeEach(() => {
  vi.clearAllMocks();
  mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
  mocks.context.mockResolvedValue({ supabase, membership: { role: "owner" } });
  mocks.loadManagedContext.mockResolvedValue(null);
  mocks.loadProvisioning.mockResolvedValue(null);
  mocks.loadInitialAccess.mockResolvedValue(null);
  mocks.loadTrustedSources.mockResolvedValue(null);
  mocks.loadPilotReadiness.mockResolvedValue(null);
  mocks.loadRelationships.mockResolvedValue([relationship]);
  mocks.loadAssignments.mockResolvedValue([{
    assignmentKey,
    displayName: "Pat Operator",
    effectiveRole: "administrator",
    scopes: ["client_core"],
    status: "active",
    version: 2,
  }]);
  mocks.loadCandidates.mockResolvedValue([{
    operatorKey,
    displayName: "Jordan Provider",
    providerRole: "owner",
  }]);
});

describe("Managed Clients control plane", () => {
  it.each(["owner", "administrator"])(
    "allows a direct %s to render safe relationship and operator controls",
    async (role) => {
      mocks.context.mockResolvedValueOnce({ supabase, membership: { role } });
      const html = renderToStaticMarkup(await ManagedClientsPage());
      const text = html.replace(/<[^>]+>/g, " ");

      for (const label of [
        "Managed Clients", "Acme Dental", "Client Core", "Service Delivery",
        "Pat Operator", "Jordan Provider", "Assign operator", "Revoke operator",
      ]) {
        expect(text).toContain(label);
      }
      expect(mocks.loadRelationships).toHaveBeenCalledWith(supabase);
      expect(mocks.loadAssignments).toHaveBeenCalledWith(supabase, relationshipKey);
      expect(mocks.loadCandidates).toHaveBeenCalledWith(supabase, relationshipKey);
      expect(text).not.toContain(operationId);
      expect(text).not.toContain(relationshipKey);
      expect(text).not.toContain(operatorKey);
      expect(text).not.toContain(assignmentKey);
      expect(html).not.toMatch(/organization_id|membership_id|relationship_id|assignment_id|operation_id/i);
      expect(html).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i);
    },
  );

  it.each(["sales_manager", "salesperson", "designer", "finance", "advertiser"])(
    "denies %s before reading managed-service data",
    async (role) => {
      mocks.context.mockResolvedValueOnce({ supabase, membership: { role } });
      await expect(ManagedClientsPage()).rejects.toThrow("NEXT_NOT_FOUND");
      expect(mocks.loadManagedContext).not.toHaveBeenCalled();
      expect(mocks.loadRelationships).not.toHaveBeenCalled();
    },
  );

  it("denies a provider administrator who is already inside managed client context", async () => {
    mocks.loadManagedContext.mockResolvedValueOnce({
      providerName: "304 Growth Systems",
      clientName: "Acme Dental",
      effectiveRole: "administrator",
      scopes: ["client_core"],
    });
    await expect(ManagedClientsPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadManagedContext).toHaveBeenCalledWith(supabase);
    expect(mocks.loadRelationships).not.toHaveBeenCalled();
  });

  it("contains a failed relationship projection through the coarse boundary", async () => {
    mocks.loadRelationships.mockRejectedValueOnce(new Error("private SQL detail"));
    await expect(ManagedClientsPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledTimes(1);
  });

  it("shows client-side revocation without querying provider operator details", async () => {
    mocks.loadRelationships.mockResolvedValueOnce([{
      ...relationship,
      perspective: "client",
      counterpartName: "304 Growth Systems",
    }]);
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html).toContain("Service provider");
    expect(html).toContain("304 Growth Systems");
    expect(html).toContain("Revoke managed access");
    expect(html).not.toContain("New operator assignment");
    expect(mocks.loadAssignments).not.toHaveBeenCalled();
    expect(mocks.loadCandidates).not.toHaveBeenCalled();
  });

  it("renders an honest empty state without hidden relationship counts", async () => {
    mocks.loadRelationships.mockResolvedValueOnce([]);
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html).toContain("No managed-service relationships");
    expect(html).toContain("Provisioning is controlled by the Atlas platform.");
    expect(html).not.toContain("0 relationships");
  });

  it("renders provisioning only when the database returns explicit platform capability context", async () => {
    mocks.loadProvisioning.mockResolvedValueOnce({
      providerName: "304 Growth Systems", organizations: [], operators: [],
    });
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html).toContain("Provisioning for 304 Growth Systems");
  });

  it("renders initial access only when the database returns explicit platform capability context", async () => {
    mocks.loadInitialAccess.mockResolvedValueOnce({ candidates: [{}], invitations: [] });
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html).toContain("Initial access for 1 Clients");
  });

  it("renders trusted source provisioning only for explicit platform capability context", async () => {
    mocks.loadTrustedSources.mockResolvedValueOnce({ targets: [{}], clients: [], sources: [] });
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html).toContain("Trusted sources for 1 targets");
  });

  it("renders pilot readiness only for explicit platform capability context", async () => {
    mocks.loadPilotReadiness.mockResolvedValueOnce([{}]);
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html).toContain("Pilot readiness for 1 Clients");
  });

  it("locks every managed mutation control while an action is pending", async () => {
    mocks.useActionState.mockReturnValue([{}, vi.fn(), true]);
    const html = renderToStaticMarkup(await ManagedClientsPage());
    expect(html.match(/<button disabled=""/g)).toHaveLength(2);
    expect(html.match(/Saving…/g)).toHaveLength(2);
    expect(html).not.toContain("Assign operator</button>");
    expect(html).not.toContain("Revoke operator</button>");
  });
});
