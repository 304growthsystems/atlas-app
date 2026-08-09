import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));

import { getCurrentContext } from "@/lib/auth";
import {
  clientResourceCommandFailure,
  executeClientContactCommand,
  executeClientLocationCommand,
  loadClientContacts,
  loadClientLocations,
} from "./client-resources";
import { ApplicationQueryError } from "./query";

const organizationId = "20000000-0000-4000-8000-000000000001";
const clientId = "40000000-0000-4000-8000-000000000001";
const contactId = "50000000-0000-4000-8000-000000000001";
const locationId = "60000000-0000-4000-8000-000000000001";
const timestamp = "2028-01-01T00:00:00.000Z";

const contactRow = (overrides: Record<string, unknown> = {}) => ({
  contact_id: contactId,
  name: "Alex Atlas",
  email: "alex@example.com",
  phone: "+1 555 0100",
  purposes: ["primary", "advertising"],
  is_primary: true,
  can_edit: true,
  can_delete: false,
  ...overrides,
});
const locationRow = (overrides: Record<string, unknown> = {}) => ({
  location_id: locationId,
  address_line_1: "1 Atlas Way",
  address_line_2: null,
  city: "Buffalo",
  state: "NY",
  postal_code: "14201",
  purposes: ["primary", "mailing"],
  is_primary: true,
  can_edit: true,
  can_delete: false,
  ...overrides,
});
const contactCommandRow = (overrides: Record<string, unknown> = {}) => ({
  contact_id: contactId,
  status: "active",
  purposes: ["primary"],
  is_primary: true,
  updated_at: timestamp,
  replayed: false,
  ...overrides,
});
const locationCommandRow = (overrides: Record<string, unknown> = {}) => ({
  location_id: locationId,
  status: "active",
  purposes: ["primary"],
  is_primary: true,
  updated_at: timestamp,
  replayed: false,
  ...overrides,
});

function context(data: unknown, error: unknown = null) {
  const rpc = vi.fn().mockResolvedValue({ data, error });
  vi.mocked(getCurrentContext).mockResolvedValue({
    supabase: { rpc }, organizationId,
    membership: { id: clientId, role: "owner", status: "active" },
  } as never);
  return rpc;
}

describe("Client Contact/Location server-only reads", () => {
  beforeEach(() => vi.clearAllMocks());

  it("loads only the exact safe Contact DTO", async () => {
    const rpc = context([contactRow()]);
    await expect(loadClientContacts(clientId, 25)).resolves.toEqual([{
      contactId,
      name: "Alex Atlas",
      email: "alex@example.com",
      phone: "+1 555 0100",
      purposes: ["primary", "advertising"],
      isPrimary: true,
      canEdit: true,
      canDelete: false,
    }]);
    expect(rpc).toHaveBeenCalledWith("get_client_contacts", {
      p_org_id: organizationId, p_client_id: clientId, p_limit: 25,
    });
  });

  it("loads only the exact safe Location DTO", async () => {
    const rpc = context([locationRow()]);
    await expect(loadClientLocations(clientId)).resolves.toMatchObject([{
      locationId, addressLine1: "1 Atlas Way", purposes: ["primary", "mailing"],
    }]);
    expect(rpc).toHaveBeenCalledWith("get_client_locations", {
      p_org_id: organizationId, p_client_id: clientId, p_limit: 100,
    });
  });

  it.each([
    ["contacts", () => loadClientContacts("bad")],
    ["locations", () => loadClientLocations(clientId, 201)],
  ])("rejects invalid %s input before auth", async (_label, load) => {
    await expect(load()).rejects.toBeInstanceOf(ApplicationQueryError);
    expect(getCurrentContext).not.toHaveBeenCalled();
  });

  it.each([
    contactRow({ organization_id: organizationId }),
    contactRow({ purposes: ["legal"] }),
    contactRow({ is_primary: "yes" }),
    contactRow({ email: "x".repeat(255) }),
  ])("rejects malformed or expanded Contact rows %#", async (row) => {
    context([row]);
    await expect(loadClientContacts(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    locationRow({ advertiser_id: clientId }),
    locationRow({ purposes: ["advertising"] }),
    locationRow({ postal_code: "x".repeat(21) }),
  ])("rejects malformed or expanded Location rows %#", async (row) => {
    context([row]);
    await expect(loadClientLocations(clientId))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});

describe("Client Contact/Location command DAL", () => {
  beforeEach(() => vi.clearAllMocks());

  it("adds only trusted Organization context to Contact commands", async () => {
    const rpc = context([contactCommandRow()]);
    await expect(executeClientContactCommand("create_client_contact", {
      p_client_id: clientId, p_operation_id: contactId, p_name: "Alex Atlas",
    })).resolves.toMatchObject({ contactId, replayed: false });
    expect(rpc).toHaveBeenCalledWith("create_client_contact", {
      p_org_id: organizationId,
      p_client_id: clientId, p_operation_id: contactId, p_name: "Alex Atlas",
    });
  });

  it("validates exact Location command results and exact replay", async () => {
    context([locationCommandRow({ replayed: true })]);
    await expect(executeClientLocationCommand("set_client_primary_location", {}))
      .resolves.toMatchObject({ locationId, replayed: true });
  });

  it.each<unknown>([
    [],
    [contactCommandRow(), contactCommandRow()],
    [contactCommandRow({ operation_id: contactId })],
    [contactCommandRow({ purposes: ["owner"] })],
  ])("rejects malformed command results %#", async (data) => {
    context(data);
    await expect(executeClientContactCommand("archive_client_contact", {}))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it.each([
    "NOT_AUTHORIZED",
    "CLIENT_CONTACT_OPERATION_CONFLICT",
    "CLIENT_CONTACT_PRIMARY_COMPATIBILITY_BLOCK",
    "CLIENT_CONTACT_PRIMARY_ARCHIVE_BLOCK",
    "CLIENT_CONTACT_INVALID_EMAIL",
    "CLIENT_LOCATION_OPERATION_CONFLICT",
    "CLIENT_LOCATION_PRIMARY_COMPATIBILITY_BLOCK",
    "CLIENT_LOCATION_CLIENT_NOT_ACTIVE",
    "CLIENT_LOCATION_NO_CHANGE",
  ] as const)("maps only stable %s failures", (token) => {
    expect(clientResourceCommandFailure({ message: `${token}: private` })).toBe(token);
  });

  it("redacts unknown database errors", () => {
    expect(clientResourceCommandFailure({ message: "secret_constraint" }))
      .toBe("CLIENT_RESOURCE_COMMAND_FAILED");
  });
});
