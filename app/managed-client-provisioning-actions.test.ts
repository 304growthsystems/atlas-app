import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ createClient: vi.fn(), revalidatePath: vi.fn() }));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import { provisionManagedClient } from "./managed-client-provisioning-actions";

const operationId = "70000000-0000-4000-8000-000000000001";
const organizations = [{ key: `mcp1_${"a".repeat(64)}`, name: "Existing Client" }];
const operators = [{ key: `mcp1_${"b".repeat(64)}`, name: "Casey Operator", role: "owner" }];

function form(mode: "create" | "existing" = "create") {
  const data = new FormData();
  data.set("mode", mode);
  data.set("organizationName", "Pilot Client");
  if (mode === "existing") data.set("organizationIndex", "0");
  data.set("timezone", "America/New_York");
  data.set("ownerEmail", "owner@pilot.example");
  data.set("operatorIndex", "0");
  data.set("effectiveRole", "administrator");
  for (const moduleName of ["atlas_core", "client_operations", "sales", "client_requests", "reporting"]) data.append("module", moduleName);
  for (const scope of ["client_core", "sales", "service_delivery", "client_requests", "reporting"]) {
    data.append("relationshipScope", scope);
    data.append("assignmentScope", scope);
  }
  return data;
}

function arrange(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  mocks.createClient.mockResolvedValue({ rpc });
  return rpc;
}

describe("managed Client provisioning action", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.spyOn(console, "error").mockImplementation(() => undefined);
  });

  it.each([
    ["create" as const, "Pilot Client", null],
    ["existing" as const, "Existing Client", organizations[0].key],
  ])("submits the server-bound %s path to the authoritative RPC", async (mode, name, key) => {
    const rpc = arrange([{
      client_key: `mcp1_${"c".repeat(64)}`,
      client_name: name,
      relationship_status: "active",
      replayed: false,
    }]);
    await expect(provisionManagedClient(
      operationId, organizations, operators, {}, form(mode),
    )).resolves.toEqual({
      success: true,
      message: `${name} is provisioned. The initial Owner invitation is prepared but no email was sent.`,
    });
    expect(rpc).toHaveBeenCalledWith("provision_managed_client", expect.objectContaining({
      p_mode: mode,
      p_existing_organization_key: key,
      p_organization_name: name,
      p_operator_key: operators[0].key,
      p_operation_id: operationId,
    }));
    expect(rpc.mock.calls[0][1]).not.toHaveProperty("direct_mail");
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/managed-clients");
  });

  it("accepts an authoritative exact replay without changing the user-facing result", async () => {
    const rpc = arrange([{
      client_key: `mcp1_${"c".repeat(64)}`,
      client_name: "Pilot Client",
      relationship_status: "active",
      replayed: true,
    }]);
    const invoke = () => provisionManagedClient(operationId, organizations, operators, {}, form());
    await expect(Promise.all([invoke(), invoke()])).resolves.toEqual([
      expect.objectContaining({ success: true }), expect.objectContaining({ success: true }),
    ]);
    expect(rpc.mock.calls[0][1]).toEqual(rpc.mock.calls[1][1]);
  });

  it.each([
    ["bad operation", "not-a-uuid", form()],
    ["missing existing choice", operationId, form("existing")],
    ["invalid timezone", operationId, (() => { const data = form(); data.set("timezone", "<bad>"); return data; })()],
    ["Direct Mail module", operationId, (() => { const data = form(); data.append("module", "direct_mail"); return data; })()],
    ["owner role escalation", operationId, (() => { const data = form(); data.set("effectiveRole", "owner"); return data; })()],
    ["duplicate scope", operationId, (() => { const data = form(); data.append("assignmentScope", "sales"); return data; })()],
  ])("rejects %s before creating a Supabase client", async (_, operation, data) => {
    await expect(provisionManagedClient(operation, [], operators, {}, data)).resolves.toEqual({
      message: "Review the managed Client provisioning details.",
    });
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it("maps exact stale and conflict failures and redacts all near-match internals", async () => {
    arrange(null, { code: "P0001", message: "MANAGED_CLIENT_PROVISIONING_STALE" });
    await expect(provisionManagedClient(operationId, organizations, operators, {}, form()))
      .resolves.toEqual({ message: "That Organization changed or is no longer eligible. Refresh and try again." });

    arrange(null, { code: "bad;sql", message: `MANAGED_CLIENT_PROVISIONING_STAL client=${organizations[0].key} ${operationId}` });
    const result = await provisionManagedClient(operationId, organizations, operators, {}, form());
    expect(result).toEqual({ message: "Managed Client provisioning could not be completed. Refresh and try again." });
    const rendered = JSON.stringify({ result, logs: vi.mocked(console.error).mock.calls });
    expect(rendered).not.toContain(organizations[0].key);
    expect(rendered).not.toContain(operationId);
    expect(rendered).not.toContain("client=");
  });

  it("fails closed on extra, missing, or malformed authoritative result fields", async () => {
    for (const row of [
      { client_name: "Pilot Client", relationship_status: "active", replayed: false },
      { client_key: "unsafe", client_name: "Pilot Client", relationship_status: "active", replayed: false, extra: true },
      { client_key: "unsafe", client_name: "Pilot Client", relationship_status: "revoked", replayed: false },
    ]) {
      arrange([row]);
      await expect(provisionManagedClient(operationId, organizations, operators, {}, form()))
        .resolves.toEqual({ message: "Managed Client provisioning could not be completed. Refresh and try again." });
    }
  });
});
