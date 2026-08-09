import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  revalidatePath: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("next/navigation", () => ({ redirect: vi.fn(), notFound: vi.fn() }));

import {
  archiveClientAction,
  createClientAction,
  restoreClientAction,
  setClientAccountOwnerAction,
  updateClientIdentityAction,
} from "./client-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "40000000-0000-4000-8000-000000000001";
const operationId = "50000000-0000-4000-8000-000000000001";
const membershipId = "30000000-0000-4000-8000-000000000001";
const row = {
  client_id: clientId,
  name: "Atlas Dental",
  status: "active",
  primary_account_owner_membership_id: membershipId,
  updated_at: "2028-01-01T00:00:00.000Z",
  replayed: false,
};

function arrange(error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : [row], error });
  mocks.context.mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: membershipId, role: "owner", status: "active" },
  });
  return rpc;
}

describe("Client Server Actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("creates a standalone Client through the controlled command", async () => {
    const rpc = arrange();
    await expect(createClientAction({
      operationId, name: "Atlas Dental",
      primaryAccountOwnerMembershipId: membershipId,
    })).resolves.toMatchObject({ ok: true, client: { clientId } });
    expect(rpc).toHaveBeenCalledWith("create_client", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_name: "Atlas Dental",
      p_primary_account_owner_membership_id: membershipId,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/clients");
  });

  it("updates canonical Client identity", async () => {
    const rpc = arrange();
    await updateClientIdentityAction({ operationId, clientId, name: "Renamed" });
    expect(rpc).toHaveBeenCalledWith("update_client_identity", expect.objectContaining({
      p_client_id: clientId, p_operation_id: operationId, p_name: "Renamed",
    }));
  });

  it.each([[membershipId], [null]])("assigns or unassigns account owner: %s", async (ownerId) => {
    const rpc = arrange();
    await setClientAccountOwnerAction({
      operationId, clientId, primaryAccountOwnerMembershipId: ownerId,
    });
    expect(rpc).toHaveBeenCalledWith("set_client_account_owner", expect.objectContaining({
      p_primary_account_owner_membership_id: ownerId,
    }));
  });

  it.each([
    [archiveClientAction, "archive_client"],
    [restoreClientAction, "restore_client"],
  ] as const)("uses explicit lifecycle command %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, clientId });
    expect(rpc).toHaveBeenCalledWith(rpcName, expect.objectContaining({
      p_client_id: clientId, p_operation_id: operationId,
    }));
  });

  it.each([
    [createClientAction, { operationId: "bad", name: "Atlas" }],
    [createClientAction, { operationId, name: "<unsafe>" }],
    [updateClientIdentityAction, { operationId, clientId: "bad", name: "Atlas" }],
    [setClientAccountOwnerAction, { operationId, clientId, primaryAccountOwnerMembershipId: "bad" }],
    [archiveClientAction, { operationId, clientId, actorRole: "owner" }],
  ] as const)("rejects invalid or authority-expanded browser input %#", async (action, input) => {
    await expect(action(input)).resolves.toEqual({
      ok: false, code: "CLIENT_INVALID_INPUT",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("returns only the stable database token and does not revalidate failures", async () => {
    arrange({ message: "CLIENT_OPERATION_CONFLICT: secret fingerprint" });
    await expect(archiveClientAction({ operationId, clientId })).resolves.toEqual({
      ok: false, code: "CLIENT_OPERATION_CONFLICT",
    });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("contains unknown database failures", async () => {
    arrange({ message: "clients_internal_constraint secret" });
    await expect(restoreClientAction({ operationId, clientId })).resolves.toEqual({
      ok: false, code: "CLIENT_COMMAND_FAILED",
    });
  });
});

