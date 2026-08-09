import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  revalidatePath: vi.fn(),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));

import {
  addClientContactPurposeAction,
  addClientLocationPurposeAction,
  archiveClientContactAction,
  archiveClientLocationAction,
  createClientContactAction,
  createClientLocationAction,
  removeClientContactPurposeAction,
  removeClientLocationPurposeAction,
  setClientPrimaryContactAction,
  setClientPrimaryLocationAction,
  updateClientContactAction,
  updateClientLocationAction,
} from "./client-resource-actions";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "40000000-0000-4000-8000-000000000001";
const contactId = "50000000-0000-4000-8000-000000000001";
const locationId = "60000000-0000-4000-8000-000000000001";
const operationId = "70000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-01T00:00:00.000Z";

const contactResult = {
  contact_id: contactId,
  status: "active",
  purposes: ["primary"],
  is_primary: true,
  updated_at: timestamp,
  replayed: false,
};
const locationResult = {
  location_id: locationId,
  status: "active",
  purposes: ["primary"],
  is_primary: true,
  updated_at: timestamp,
  replayed: false,
};

function arrange(data: unknown = [contactResult], error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data: error ? null : data, error });
  mocks.context.mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: clientId, role: "owner", status: "active" },
  });
  return rpc;
}

describe("Client Contact/Location Server Actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("creates a Client-only Contact through the controlled command", async () => {
    const rpc = arrange();
    await expect(createClientContactAction({
      operationId,
      clientId,
      name: "Alex Atlas",
      email: "alex@example.com",
      phone: null,
      purposes: ["primary", "advertising"],
    })).resolves.toMatchObject({ ok: true, contact: { contactId } });
    expect(rpc).toHaveBeenCalledWith("create_client_contact", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_operation_id: operationId,
      p_name: "Alex Atlas",
      p_email: "alex@example.com",
      p_phone: null,
      p_purposes: ["primary", "advertising"],
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/clients");
  });

  it("updates explicit Contact fields without accepting authority", async () => {
    const rpc = arrange();
    await updateClientContactAction({
      operationId, clientId, contactId, name: "Alex Updated",
      email: null, phone: "+1 555 0101",
    });
    expect(rpc).toHaveBeenCalledWith("update_client_contact", expect.objectContaining({
      p_org_id: organizationId, p_contact_id: contactId,
      p_name: "Alex Updated", p_email: null,
    }));
  });

  it.each([
    [addClientContactPurposeAction, "add_client_contact_purpose"],
    [removeClientContactPurposeAction, "remove_client_contact_purpose"],
  ] as const)("uses narrow Contact purpose command %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, clientId, contactId, purpose: "billing" });
    expect(rpc).toHaveBeenCalledWith(rpcName, expect.objectContaining({
      p_purpose: "billing", p_contact_id: contactId,
    }));
  });

  it.each([
    [setClientPrimaryContactAction, "set_client_primary_contact"],
    [archiveClientContactAction, "archive_client_contact"],
  ] as const)("uses narrow Contact identity command %s", async (action, rpcName) => {
    const rpc = arrange();
    await action({ operationId, clientId, contactId });
    expect(rpc).toHaveBeenCalledWith(rpcName, expect.objectContaining({
      p_contact_id: contactId, p_operation_id: operationId,
    }));
  });

  it("creates a Client-only Location through the controlled command", async () => {
    const rpc = arrange([locationResult]);
    await expect(createClientLocationAction({
      operationId, clientId, addressLine1: "1 Atlas Way", addressLine2: null,
      city: "Buffalo", state: "NY", postalCode: "14201",
      purposes: ["primary", "mailing"],
    })).resolves.toMatchObject({ ok: true, location: { locationId } });
    expect(rpc).toHaveBeenCalledWith("create_client_location", {
      p_org_id: organizationId,
      p_client_id: clientId,
      p_operation_id: operationId,
      p_address_line_1: "1 Atlas Way",
      p_address_line_2: null,
      p_city: "Buffalo",
      p_state: "NY",
      p_postal_code: "14201",
      p_purposes: ["primary", "mailing"],
    });
  });

  it("updates only explicit Location fields", async () => {
    const rpc = arrange([locationResult]);
    await updateClientLocationAction({
      operationId, clientId, locationId, addressLine1: "2 Atlas Way",
      addressLine2: null, city: "Buffalo", state: "NY", postalCode: "14201",
    });
    expect(rpc).toHaveBeenCalledWith("update_client_location", expect.objectContaining({
      p_location_id: locationId, p_address_line_1: "2 Atlas Way",
    }));
  });

  it.each([
    [addClientLocationPurposeAction, "add_client_location_purpose", { purpose: "service" }],
    [removeClientLocationPurposeAction, "remove_client_location_purpose", { purpose: "service" }],
    [setClientPrimaryLocationAction, "set_client_primary_location", {}],
    [archiveClientLocationAction, "archive_client_location", {}],
  ] as const)("uses narrow Location command %s", async (action, rpcName, extra) => {
    const rpc = arrange([locationResult]);
    await action({ operationId, clientId, locationId, ...extra });
    expect(rpc).toHaveBeenCalledWith(rpcName, expect.objectContaining({
      p_location_id: locationId, p_operation_id: operationId,
    }));
  });

  it.each([
    [createClientContactAction, {
      operationId, clientId, name: "<script>", purposes: [],
    }, "CLIENT_CONTACT_INVALID_INPUT"],
    [createClientContactAction, {
      operationId, clientId, name: "Alex", purposes: ["legal"],
    }, "CLIENT_CONTACT_INVALID_INPUT"],
    [createClientLocationAction, {
      operationId, clientId, addressLine1: "1 Main", city: "Buffalo",
      state: "NY", postalCode: "14201", purposes: [], actorRole: "owner",
    }, "CLIENT_LOCATION_INVALID_INPUT"],
  ] as const)("rejects unsafe or expanded browser input", async (action, input, code) => {
    await expect(action(input)).resolves.toEqual({ ok: false, code });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("returns only stable failure tokens", async () => {
    arrange(null, { message: "CLIENT_CONTACT_OPERATION_CONFLICT private" });
    await expect(archiveClientContactAction({ operationId, clientId, contactId }))
      .resolves.toEqual({ ok: false, code: "CLIENT_CONTACT_OPERATION_CONFLICT" });
  });

  it("redacts unknown database failures", async () => {
    arrange(null, { message: "client_contact_operations_secret" });
    await expect(archiveClientContactAction({ operationId, clientId, contactId }))
      .resolves.toEqual({ ok: false, code: "CLIENT_RESOURCE_COMMAND_FAILED" });
  });
});
