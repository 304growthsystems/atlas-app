import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));
vi.mock("next/navigation", () => ({
  notFound: vi.fn(),
  redirect: vi.fn(),
}));

import { getCurrentContext } from "@/lib/auth";
import {
  clientCommandFailure,
  executeClientCommand,
  loadClient,
  loadClientAccountOwnerOptions,
  loadClients,
} from "./client-access";
import { ApplicationQueryError } from "./query";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "40000000-0000-4000-8000-000000000001";
const membershipId = "30000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-01T00:00:00.000Z";

const clientRow = (overrides: Record<string, unknown> = {}) => ({
  client_id: clientId,
  name: "Atlas Dental",
  status: "active",
  primary_account_owner_display_name: "Sam Sales",
  has_account_owner: true,
  is_advertiser: true,
  advertiser_status: "active",
  created_at: timestamp,
  updated_at: timestamp,
  can_edit: true,
  can_assign_owner: true,
  can_archive: true,
  ...overrides,
});

const commandRow = (overrides: Record<string, unknown> = {}) => ({
  client_id: clientId,
  name: "Atlas Dental",
  status: "active",
  primary_account_owner_membership_id: membershipId,
  updated_at: timestamp,
  replayed: false,
  ...overrides,
});

const malformedCommandResults: unknown[] = [
  [],
  [commandRow(), commandRow()],
  [commandRow({ operation_id: "secret" })],
  [commandRow({ replayed: "yes" })],
];

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    supabase: { rpc },
    organizationId,
    membership: { id: membershipId, role: "owner", status: "active" },
  } as never);
  return rpc;
}

describe("Client server-only read boundary", () => {
  beforeEach(() => vi.clearAllMocks());

  it("loads the exact safe Client DTO through the trusted org RPC", async () => {
    const rpc = context([clientRow()]);
    await expect(loadClients()).resolves.toEqual([{
      clientId,
      name: "Atlas Dental",
      status: "active",
      primaryAccountOwnerDisplayName: "Sam Sales",
      hasAccountOwner: true,
      isAdvertiser: true,
      advertiserStatus: "active",
      createdAt: timestamp,
      updatedAt: timestamp,
      canEdit: true,
      canAssignOwner: true,
      canArchive: true,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_clients", {
      p_org_id: organizationId,
      p_status: "active",
      p_limit: 100,
    });
  });

  it("loads one exact Client without scanning the directory", async () => {
    const rpc = context([clientRow()]);
    await expect(loadClient(clientId)).resolves.toMatchObject({ clientId });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("get_client", {
      p_org_id: organizationId,
      p_client_id: clientId,
    });
  });

  it("coarsens a missing exact Client to null", async () => {
    context([]);
    await expect(loadClient(clientId)).resolves.toBeNull();
  });

  it("rejects malformed exact Client IDs before auth", async () => {
    await expect(loadClient("not-a-client"))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it.each(["active", "archived", "all"] as const)("accepts explicit %s status scope", async (status) => {
    const rpc = context([]);
    await loadClients(status, 17);
    expect(rpc).toHaveBeenCalledWith("get_clients", expect.objectContaining({
      p_status: status, p_limit: 17,
    }));
  });

  it.each([["bad", 100], ["all", 0], ["all", 201], ["all", 1.5]])(
    "rejects invalid directory input %s/%s before auth",
    async (status, limit) => {
      await expect(loadClients(status as never, limit as number))
        .rejects.toBeInstanceOf(ApplicationQueryError);
      expect(getCurrentContext).not.toHaveBeenCalled();
    },
  );

  it.each([
    { hidden: "secret" },
    { client_id: "bad" },
    { status: "pending" },
    { can_edit: "yes" },
    { created_at: "not-a-date" },
  ])("rejects malformed or expanded Client rows %#", async (override) => {
    context([clientRow(override)]);
    await expect(loadClients()).rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("loads owner options without accepting identity expansion", async () => {
    const rpc = context([{
      membership_id: membershipId,
      display_name: "Sam Sales",
      role: "salesperson",
    }]);
    await expect(loadClientAccountOwnerOptions()).resolves.toEqual([{
      membershipId,
      displayName: "Sam Sales",
      role: "salesperson",
    }]);
    expect(rpc).toHaveBeenCalledWith("get_client_account_owner_options", {
      p_org_id: organizationId,
    });
  });

  it.each([
    { email: "secret@example.com" },
    { profile_id: clientId },
    { user_id: clientId },
    { role: "finance" },
    { display_name: "" },
  ])("rejects unsafe owner-option shape %#", async (expansion) => {
    const base = {
      membership_id: membershipId,
      display_name: "Sam Sales",
      role: "salesperson",
    };
    context([{ ...base, ...expansion }]);
    await expect(loadClientAccountOwnerOptions())
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

describe("Client command DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("adds only trusted organization context to a command", async () => {
    const rpc = context([commandRow()]);
    await expect(executeClientCommand("create_client", {
      p_operation_id: clientId,
      p_name: "Atlas Dental",
      p_primary_account_owner_membership_id: null,
    })).resolves.toMatchObject({ clientId, replayed: false });
    expect(rpc).toHaveBeenCalledWith("create_client", {
      p_org_id: organizationId,
      p_operation_id: clientId,
      p_name: "Atlas Dental",
      p_primary_account_owner_membership_id: null,
    });
  });

  it("accepts explicit exact replay evidence", async () => {
    context([commandRow({ replayed: true })]);
    await expect(executeClientCommand("restore_client", {}))
      .resolves.toMatchObject({ replayed: true });
  });

  it.each(malformedCommandResults)("rejects malformed command result %#", async (data) => {
    context(data);
    await expect(executeClientCommand("archive_client", {}))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    "NOT_AUTHORIZED", "CLIENT_NOT_FOUND", "CLIENT_INVALID_INPUT",
    "CLIENT_NAME_CONFLICT", "CLIENT_ACCOUNT_OWNER_INVALID",
    "CLIENT_OPERATION_CONFLICT", "CLIENT_ACTIVE_SERVICE_BLOCK", "CLIENT_NO_CHANGE",
  ] as const)("maps only stable %s command token", (token) => {
    expect(clientCommandFailure({ message: `${token}: private detail` })).toBe(token);
  });

  it("contains unknown database errors", () => {
    expect(clientCommandFailure({ message: "constraint clients_secret" }))
      .toBe("CLIENT_COMMAND_FAILED");
  });
});
