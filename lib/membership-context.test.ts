import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import { ApplicationQueryError } from "./query";
import {
  loadCurrentMembershipContext,
  loadOrganizationChoices,
} from "./membership-context";

const organizationId = "20000000-0000-4000-8000-000000000001";
const membershipId = "30000000-0000-4000-8000-000000000001";
const organizationKey = `org1_${"a".repeat(64)}`;
const managedOrganizationKey = `msp1_${"b".repeat(64)}`;

function client(data: unknown, error: unknown = null) {
  return { rpc: vi.fn().mockResolvedValue({ data, error }) };
}

describe("Membership context projections", () => {
  beforeEach(() => vi.clearAllMocks());

  it("accepts only an opaque self-choice projection", async () => {
    const supabase = client([{
      organization_key: organizationKey,
      organization_name: "Atlas",
      membership_role: "owner",
    }]);
    await expect(loadOrganizationChoices(supabase)).resolves.toEqual([{
      organizationKey,
      organizationName: "Atlas",
      role: "owner",
    }]);
    expect(supabase.rpc).toHaveBeenCalledWith("get_my_organization_choices");
    expect(JSON.stringify(await loadOrganizationChoices(supabase))).not.toContain(organizationId);
  });

  it("accepts an opaque managed assignment choice without exposing authority identifiers", async () => {
    const supabase = client([{
      organization_key: managedOrganizationKey,
      organization_name: "Managed Client",
      membership_role: "administrator",
    }]);

    await expect(loadOrganizationChoices(supabase)).resolves.toEqual([{
      organizationKey: managedOrganizationKey,
      organizationName: "Managed Client",
      role: "administrator",
    }]);
    expect(JSON.stringify(await loadOrganizationChoices(supabase))).not.toContain(organizationId);
  });

  it("accepts exactly one authoritative selected context", async () => {
    const supabase = client([{
      membership_id: membershipId,
      organization_id: organizationId,
      organization_name: "Atlas",
      membership_role: "administrator",
      membership_status: "active",
    }]);
    await expect(loadCurrentMembershipContext(supabase)).resolves.toEqual({
      id: membershipId,
      organization_id: organizationId,
      role: "administrator",
      status: "active",
      organizations: {
        id: organizationId,
        name: "Atlas",
        status: "active",
      },
    });
  });

  it("returns null for no selected internal context", async () => {
    await expect(loadCurrentMembershipContext(client([]))).resolves.toBeNull();
  });

  it.each([
    ["  Atlas Pilot  ", "Atlas Pilot"],
    ["\uff21tlas", "Atlas"],
    ["<unsafe>", "Organization"],
    [organizationId, "Organization"],
    [`org1_${"b".repeat(64)}`, "Organization"],
    ["private@example.com", "Organization"],
    ["organization_id", "Organization"],
    ["x".repeat(161), "Organization"],
    ["unsafe\u0000name", "Organization"],
    ["unsafe\u202ename", "Organization"],
    ["unsafe\u2066name", "Organization"],
    ["unsafe\u200bname", "Organization"],
  ])("normalizes or redacts selected Organization presentation safely", async (name, expected) => {
    const row = {
      membership_id: membershipId,
      organization_id: organizationId,
      organization_name: name,
      membership_role: "owner",
      membership_status: "active",
    };
    const context = await loadCurrentMembershipContext(client([row]));
    expect(context?.organizations.name).toBe(expected);
  });

  it.each([
    ["  Cafe\u0301  ", "Café"],
    ["<unsafe>", "Organization 1"],
    [organizationId, "Organization 1"],
    [`org1_${"b".repeat(64)}`, "Organization 1"],
    ["private@example.com", "Organization 1"],
    ["storage/artwork-assets/private", "Organization 1"],
  ])("normalizes or redacts legacy Organization presentation safely", async (name, expected) => {
    const rows = [{
      organization_key: organizationKey,
      organization_name: name,
      membership_role: "owner",
    }];
    await expect(loadOrganizationChoices(client(rows))).resolves.toEqual([{
      organizationKey,
      organizationName: expected,
      role: "owner",
    }]);
  });

  it("disambiguates multiple redacted Organization choices safely", async () => {
    const rows = [
      { organization_key: organizationKey, organization_name: organizationId, membership_role: "owner" },
      { organization_key: `org1_${"b".repeat(64)}`, organization_name: "private@example.com", membership_role: "administrator" },
    ];
    const choices = await loadOrganizationChoices(client(rows));
    expect(choices.map((choice) => choice.organizationName))
      .toEqual(["Organization 1", "Organization 2"]);
  });

  it.each([
    [{ organization_key: organizationId, organization_name: "Atlas", membership_role: "owner" }],
    [{ organization_key: `msp2_${"a".repeat(64)}`, organization_name: "Atlas", membership_role: "owner" }],
    [{ organization_key: organizationKey, organization_name: "Atlas", membership_role: "unknown" }],
    [{ organization_key: organizationKey, organization_name: 42, membership_role: "owner" }],
    [{ organization_key: organizationKey, organization_name: "Atlas", membership_role: "owner", user_id: membershipId }],
  ])("fails closed on malformed or authority-expanded choices %#", async (row) => {
    await expect(loadOrganizationChoices(client([row])))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });

  it("fails closed on multiple or malformed selected contexts", async () => {
    const row = {
      membership_id: membershipId,
      organization_id: organizationId,
      organization_name: "Atlas",
      membership_role: "owner",
      membership_status: "active",
    };
    await expect(loadCurrentMembershipContext(client([row, row])))
      .rejects.toBeInstanceOf(ApplicationQueryError);
    await expect(loadCurrentMembershipContext(client([{ ...row, user_id: membershipId }])))
      .rejects.toBeInstanceOf(ApplicationQueryError);
  });
});
