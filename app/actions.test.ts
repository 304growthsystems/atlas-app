import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  createClient: vi.fn(),
  createStorageAdminClient: vi.fn(),
  prepareCampaignProductionPackage: vi.fn(),
  redirect: vi.fn(),
  revalidatePath: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("@/lib/supabase/storage-admin", () => ({
  createStorageAdminClient: mocks.createStorageAdminClient,
}));
vi.mock("@/lib/production-package", () => {
  class ProductionPackageError extends Error {
    constructor(token: string) {
      super(token);
      this.name = "ProductionPackageError";
    }
  }

  return {
    prepareCampaignProductionPackage: mocks.prepareCampaignProductionPackage,
    ProductionPackageError,
  };
});
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import { abandonArtworkAssetUpload, allocatePaymentReceiptToPlacement, clearPaymentReceipt, completeCampaignCloseout, confirmReservedPlacement, consumeArtworkAssetIntakesIntoVersion, createAdvertiser, createArtworkAssetAccess, createCampaign, createCampaignProductionPackage, createCampaignRenewalOpportunity, createOrganization, ensurePlacementPaymentRequirement, finalizeArtworkAssetUpload, login, recordCampaignFulfillment, recordPaymentAllocationReversal, recordPaymentReceipt, releaseCampaignToReadyForPrint, releaseCurrentArtworkVersionForPrint, requestPlacementArtwork, reserveArtworkAssetUpload, reserveSlot, reviewCurrentArtworkVersion, setActiveOrganization, submitCampaignToPrinter, transitionArtwork, waivePlacementPaymentRequirement } from "./actions";
import { ProductionPackageError } from "@/lib/production-package";
import {
  ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS,
  safeArtworkDownloadFilename,
} from "@/lib/artwork-asset-access";

const advertiserForm = () => {
  const form = new FormData();
  Object.entries({
    businessName: "Atlas Dental",
    category: "Dental",
    contactName: "Alex Morgan",
    email: "alex@example.com",
    phone: "555-0100",
    addressLine1: "1 Main Street",
    addressLine2: "",
    city: "Wheeling",
    state: "WV",
    postalCode: "26003",
  }).forEach(([key, value]) => form.set(key, value));
  return form;
};

function organizationForm(name = "Atlas Local", timezone = "America/New_York") {
  const form = new FormData();
  form.set("name", name);
  form.set("timezone", timezone);
  form.set("organizationId", "00000000-0000-4000-8000-000000000999");
  form.set("role", "owner");
  return form;
}

describe("login invitation continuation", () => {
  beforeEach(() => vi.clearAllMocks());

  it("returns only to a canonical opaque invitation path", async () => {
    const signInWithPassword = vi.fn().mockResolvedValue({ error: null });
    mocks.createClient.mockResolvedValue({ auth: { signInWithPassword } });
    const secret = `aci1_${"a".repeat(64)}`;
    const form = new FormData();
    form.set("email", "owner@example.test");
    form.set("password", "safe-password");
    form.set("next", `/invitations/${secret}`);
    await login({}, form);
    expect(mocks.redirect).toHaveBeenCalledWith(`/invitations/${secret}`);
    expect(signInWithPassword).toHaveBeenCalledWith({
      email: "owner@example.test", password: "safe-password",
    });
  });

  it("falls back to Dashboard for external or malformed continuations", async () => {
    mocks.createClient.mockResolvedValue({
      auth: { signInWithPassword: vi.fn().mockResolvedValue({ error: null }) },
    });
    const form = new FormData();
    form.set("email", "owner@example.test");
    form.set("password", "safe-password");
    form.set("next", "https://attacker.example/steal");
    await login({}, form);
    expect(mocks.redirect).toHaveBeenCalledWith("/dashboard");
  });
});

describe("createOrganization", () => {
  beforeEach(() => vi.clearAllMocks());

  it("creates through only the explicit-timezone RPC and verifies its UUID", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: "00000000-0000-4000-8000-000000000001",
      error: null,
    });
    mocks.createClient.mockResolvedValue({ rpc });

    await createOrganization({}, organizationForm(" Atlas Local ", " America/Chicago "));

    expect(rpc).toHaveBeenCalledWith(
      "create_organization_with_owner_and_timezone",
      { org_name: "Atlas Local", org_timezone: "America/Chicago" },
    );
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(mocks.redirect).toHaveBeenCalledWith("/dashboard");
  });

  it("uses Unicode code-point bounds and rejects missing setup before the RPC", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: "00000000-0000-4000-8000-000000000001",
      error: null,
    });
    mocks.createClient.mockResolvedValue({ rpc });

    await expect(createOrganization({}, organizationForm("😀".repeat(160))))
      .resolves.toBeUndefined();
    expect(rpc).toHaveBeenCalledTimes(1);

    vi.clearAllMocks();
    const tooLong = await createOrganization({}, organizationForm("😀".repeat(161)));
    expect(tooLong.errors?.name).toEqual([
      "Organization name must be 160 characters or fewer.",
    ]);
    expect(mocks.createClient).not.toHaveBeenCalled();

    const missing = await createOrganization({}, new FormData());
    expect(missing.errors).toMatchObject({
      name: ["Organization name is required."],
      timezone: ["Timezone is required."],
    });
    expect(JSON.stringify(missing)).not.toContain("null");
  });

  it("maps authoritative timezone rejection without exposing backend details", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: null,
      error: { code: "22023", message: "INVALID_ORGANIZATION: private SQL context" },
    });
    mocks.createClient.mockResolvedValue({ rpc });

    const result = await createOrganization({}, organizationForm("Atlas Local", "Not/A_Timezone"));

    expect(result).toEqual({
      errors: { timezone: ["Choose a timezone recognized by the database."] },
      values: { name: "Atlas Local", timezone: "Not/A_Timezone" },
      message: "Review the Organization setup details.",
    });
    expect(JSON.stringify(result)).not.toContain("private SQL context");
    expect(mocks.redirect).not.toHaveBeenCalled();
  });

  it("redacts unexpected failures and fails closed on malformed success", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({
        data: null,
        error: { code: "XX000", message: "storage/private secret" },
      })
      .mockResolvedValueOnce({ data: "not-a-uuid", error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const failed = await createOrganization({}, organizationForm());
    expect(failed.message).toBe("The Organization could not be created. Please try again.");
    expect(JSON.stringify(failed)).not.toContain("storage/private");
    expect(consoleError).toHaveBeenCalledWith(
      "Organization creation failed",
      { code: "XX000" },
    );

    const malformed = await createOrganization({}, organizationForm());
    expect(malformed.message).toBe("The Organization could not be verified. Please try again.");
    expect(mocks.redirect).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });
});

describe("setActiveOrganization", () => {
  beforeEach(() => vi.clearAllMocks());

  it("switches through only an opaque self-choice key", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: true, error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const form = new FormData();
    const organizationKey = `org1_${"a".repeat(64)}`;
    form.set("organizationKey", organizationKey);

    await setActiveOrganization({}, form);

    expect(rpc).toHaveBeenCalledWith("set_active_organization_by_key", {
      p_organization_key: organizationKey,
    });
    expect(rpc).not.toHaveBeenCalledWith("set_active_organization", expect.anything());
    expect(mocks.redirect).toHaveBeenCalledWith("/dashboard");
  });

  it("switches a managed assignment through only its dedicated opaque key RPC", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: true, error: null });
    mocks.createClient.mockResolvedValue({ rpc });
    const form = new FormData();
    const organizationKey = `msp1_${"b".repeat(64)}`;
    form.set("organizationKey", organizationKey);

    await setActiveOrganization({}, form);

    expect(rpc).toHaveBeenCalledWith("set_active_managed_organization_by_key", {
      p_assignment_key: organizationKey,
    });
    expect(rpc).not.toHaveBeenCalledWith("set_active_organization_by_key", expect.anything());
    expect(mocks.redirect).toHaveBeenCalledWith("/dashboard");
  });

  it("rejects raw UUID and malformed choices before creating a client", async () => {
    const form = new FormData();
    form.set("organizationKey", "20000000-0000-4000-8000-000000000001");
    await expect(setActiveOrganization({}, form)).resolves.toEqual({
      message: "Select a valid organization.",
    });
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it.each([`msp2_${"a".repeat(64)}`, `msp1_${"A".repeat(64)}`, "msp1_short"])(
    "rejects a malformed managed choice before creating a client: %s",
    async (organizationKey) => {
      const form = new FormData();
      form.set("organizationKey", organizationKey);
      await expect(setActiveOrganization({}, form)).resolves.toEqual({
        message: "Select a valid organization.",
      });
      expect(mocks.createClient).not.toHaveBeenCalled();
    },
  );

  it("redacts authoritative selection failures", async () => {
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const rpc = vi.fn().mockResolvedValue({
      data: null,
      error: { code: "42501", message: "INVALID_ACTIVE_ORGANIZATION: private membership detail" },
    });
    mocks.createClient.mockResolvedValue({ rpc });
    const form = new FormData();
    form.set("organizationKey", `org1_${"a".repeat(64)}`);
    const result = await setActiveOrganization({}, form);
    expect(result.message).toBe("You are not authorized to perform this action.");
    expect(JSON.stringify(result)).not.toContain("private membership detail");
    consoleError.mockRestore();
  });

  it.each([null, false, "true", { selected: true }])(
    "fails closed when the selection result is malformed: %#",
    async (data) => {
      const rpc = vi.fn().mockResolvedValue({ data, error: null });
      mocks.createClient.mockResolvedValue({ rpc });
      const form = new FormData();
      form.set("organizationKey", `org1_${"a".repeat(64)}`);

      await expect(setActiveOrganization({}, form)).resolves.toEqual({
        message: "The organization selection could not be verified. Please try again.",
      });
      expect(mocks.redirect).not.toHaveBeenCalled();
    },
  );
});

describe("reserveSlot", () => {
  const organizationId = "10000000-0000-4000-8000-000000000001";
  const campaignId = "20000000-0000-4000-8000-000000000001";
  const slotId = "30000000-0000-4000-8000-000000000001";
  const advertiserId = "40000000-0000-4000-8000-000000000001";
  const advertiserKey = `cc1_${"b".repeat(64)}`;
  const opportunityKey = `cc1_${"a".repeat(64)}`;
  const operationId = "50000000-0000-4000-8000-000000000001";

  function reservationForm(selected = false) {
    const form = new FormData();
    form.set("campaignId", campaignId);
    form.set("slotId", slotId);
    form.set("advertiserRef", selected ? advertiserKey : advertiserId);
    form.set("salePrice", "125.00");
    if (selected) {
      form.set("opportunityKey", opportunityKey);
      form.set("operationId", operationId);
    }
    return form;
  }

  function arrange(data: unknown, error: unknown = null, role = "owner") {
    const rpc = vi.fn().mockResolvedValue({ data, error });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role },
    });
    return rpc;
  }

  beforeEach(() => vi.clearAllMocks());

  it("preserves the exact general reservation signature when no Opportunity applies", async () => {
    const rpc = arrange([{ placement_id: slotId, campaign_id: campaignId }]);

    await expect(reserveSlot({}, reservationForm())).resolves.toEqual({
      success: true,
      message: "Slot reserved.",
    });

    expect(rpc).toHaveBeenCalledWith("reserve_campaign_slot", {
      org_id: organizationId,
      slot_id: slotId,
      advertiser_id: advertiserId,
      sale_price_cents: 12500,
    });
  });

  it("sends the opaque Opportunity and operation identity and accepts exact replay", async () => {
    const rpc = arrange([{
      placement_id: slotId,
      campaign_id: campaignId,
      replayed: true,
    }], null, "salesperson");

    await expect(reserveSlot({}, reservationForm(true))).resolves.toEqual({
      success: true,
      message: "Slot reservation was already completed.",
    });

    expect(rpc).toHaveBeenCalledWith("reserve_campaign_slot", {
      org_id: organizationId,
      slot_id: slotId,
      advertiser_key: advertiserKey,
      sale_price_cents: 12500,
      opportunity_key: opportunityKey,
      operation_id: operationId,
    });
    expect(mocks.revalidatePath).toHaveBeenCalledWith(`/campaigns/${campaignId}`);
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/pipeline");
  });

  it("requires Opportunity and operation identity as one pair before authority lookup", async () => {
    const form = reservationForm();
    form.set("opportunityKey", opportunityKey);

    const result = await reserveSlot({}, form);

    expect(result.message).toBe("Review the reservation.");
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    ["RESERVATION_OPPORTUNITY_REQUIRED", "Choose the active Opportunity"],
    ["RESERVATION_OPPORTUNITY_STALE", "selected Opportunity changed"],
    ["RESERVATION_OPERATION_CONFLICT", "no longer matches"],
    ["RESERVATION_CONCURRENT_STATE_CHANGE", "changed concurrently"],
  ])("redacts authoritative %s failures", async (message, expected) => {
    arrange(null, { code: "55000", message, details: "private database identity" });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await reserveSlot({}, reservationForm(true));

    expect(result.message).toContain(expected);
    expect(JSON.stringify(result)).not.toContain("private database identity");
    expect(JSON.stringify(consoleError.mock.calls)).not.toContain("private database identity");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("fails closed on malformed selected-reservation success", async () => {
    arrange([{ placement_id: slotId, campaign_id: campaignId }]);

    const result = await reserveSlot({}, reservationForm(true));

    expect(result).toEqual({
      message: "The reservation completed but its campaign could not be refreshed.",
    });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["non-array", { placement_id: slotId, campaign_id: campaignId, replayed: false }],
    ["empty array", []],
    ["several rows", [
      { placement_id: slotId, campaign_id: campaignId, replayed: false },
      { placement_id: slotId, campaign_id: campaignId, replayed: false },
    ]],
    ["extra field", [{
      placement_id: slotId,
      campaign_id: campaignId,
      replayed: false,
      organization_id: organizationId,
    }]],
    ["invalid placement", [{
      placement_id: "not-a-placement",
      campaign_id: campaignId,
      replayed: false,
    }]],
    ["wrong campaign", [{
      placement_id: slotId,
      campaign_id: "20000000-0000-4000-8000-000000000002",
      replayed: false,
    }]],
  ])("fails closed on %s selected-reservation success", async (_label, data) => {
    arrange(data);

    const result = await reserveSlot({}, reservationForm(true));

    expect(result).toEqual({
      message: "The reservation completed but its campaign could not be refreshed.",
    });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("redacts thrown context failures and logs only a safe code", async () => {
    mocks.context.mockRejectedValue({
      code: "42501",
      message: "NOT_AUTHORIZED private database identity",
      details: "private membership identifier",
    });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await reserveSlot({}, reservationForm(true));

    expect(result.message).toBe("You are not authorized to perform this action.");
    expect(JSON.stringify(result)).not.toContain("private database identity");
    expect(consoleError).toHaveBeenCalledWith("Reservation failed", { code: "42501" });
    expect(JSON.stringify(consoleError.mock.calls)).not.toContain("private database identity");
    consoleError.mockRestore();
  });
});

describe("createAdvertiser", () => {
  beforeEach(() => vi.clearAllMocks());

  it("revalidates and redirects after one successful RPC without logging NEXT_REDIRECT", async () => {
    const rpc = vi.fn().mockResolvedValue({ error: null });
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId: "00000000-0000-4000-8000-000000000001",
      membership: { role: "owner" },
    });
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    await expect(createAdvertiser({}, advertiserForm())).rejects.toBe(redirectError);

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/advertisers");
    expect(mocks.redirect).toHaveBeenCalledWith("/advertisers?created=1");
    expect(consoleError).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("returns a safe state and does not redirect when the RPC fails", async () => {
    const rpc = vi.fn().mockResolvedValue({ error: { code: "23505", message: "constraint secret" } });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId: "00000000-0000-4000-8000-000000000001",
      membership: { role: "owner" },
    });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    await expect(createAdvertiser({}, advertiserForm())).resolves.toEqual({
      message: "An advertiser with that name already exists in this organization.",
    });

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    expect(mocks.redirect).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });
});

const validCampaignValues = {
  name: "Spring Mailer", territory: "Ohio Valley", productType: "Postcard",
  publicationDate: "2028-03-05", salesDeadline: "2028-03-01", artworkDeadline: "2028-03-02",
  proofDeadline: "2028-03-03", printDeadline: "2028-03-04", mailingQuantity: "12500",
  estimatedPrintingCost: "1,234.56", estimatedPostageCost: "2500.10", slotCount: "8", standardSlotPrice: "495.00",
};
function campaignForm(overrides: Record<string, string | undefined> = {}, checked = true) {
  const form = new FormData();
  Object.entries({ ...validCampaignValues, ...overrides }).forEach(([key, value]) => { if (value !== undefined) form.set(key, value); });
  if (checked) form.set("categoryExclusivity", "on");
  return form;
}

describe("createCampaign", () => {
  beforeEach(() => { vi.clearAllMocks(); mocks.redirect.mockReset(); });
  function arrangeRpc(data: unknown = "50000000-0000-4000-8000-000000000001") {
    const rpc = vi.fn().mockResolvedValue({ data, error: null });
    mocks.context.mockResolvedValue({ supabase: { rpc }, organizationId: "20000000-0000-4000-8000-000000000001", membership: { role: "owner" } });
    return rpc;
  }

  it.each([[true, true], [false, false]])("maps valid values and checkbox %s into one RPC call", async (checked, expected) => {
    const rpc = arrangeRpc();
    await createCampaign({}, campaignForm({}, checked));
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("create_campaign_with_slots", expect.objectContaining({ payload: expect.objectContaining({
      estimated_printing_cost_cents: 123456, estimated_postage_cost_cents: 250010,
      standard_slot_price_cents: 49500, category_exclusivity_enabled: expected,
    }) }));
  });

  it.each([["territory", "Territory is required."], ["productType", "Product type is required."]])("returns a field error and preserves values when %s is missing", async (field, message) => {
    const rpc = arrangeRpc();
    const state = await createCampaign({}, campaignForm({ [field]: undefined }));
    expect(state.errors?.[field]).toContain(message);
    expect(state.values?.name).toBe(validCampaignValues.name);
    expect(state.values?.categoryExclusivity).toBe(true);
    expect(rpc).not.toHaveBeenCalled();
  });

  it.each([
    ["fractional quantity", { mailingQuantity: "1.5" }, "mailingQuantity"],
    ["invalid currency", { standardSlotPrice: "12.345" }, "standardSlotPrice"],
    ["deadline ordering", { proofDeadline: "2028-03-01" }, "proofDeadline"],
  ])("rejects %s without an RPC call", async (_label, override, field) => {
    const rpc = arrangeRpc();
    const state = await createCampaign({}, campaignForm(override));
    expect(state.errors?.[field]).toBeTruthy();
    expect(rpc).not.toHaveBeenCalled();
  });

  it("revalidates and redirects to the authoritative RPC campaign id without swallowing NEXT_REDIRECT", async () => {
    const id = "50000000-0000-4000-8000-000000000099";
    arrangeRpc(id);
    const redirectError = new Error("NEXT_REDIRECT");
    mocks.redirect.mockImplementation(() => { throw redirectError; });
    await expect(createCampaign({}, campaignForm())).rejects.toBe(redirectError);
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/campaigns");
    expect(mocks.redirect).toHaveBeenCalledWith(`/campaigns/${id}`);
  });
});

const artworkForm = (overrides: Record<string, string | undefined> = {}) => {
  const form = new FormData();
  Object.entries({
    placementId: "80000000-0000-4000-8000-000000000001",
    status: "revision_required",
    ...overrides,
  }).forEach(([key, value]) => {
    if (value !== undefined) form.set(key, value);
  });
  return form;
};

describe("transitionArtwork", () => {
  beforeEach(() => { vi.clearAllMocks(); mocks.redirect.mockReset(); });

  function arrangeContext({
    role = "owner",
    membershipId = "30000000-0000-4000-8000-000000000001",
    placementAssignedMembershipId = membershipId,
    opportunityAssignedMembershipId = membershipId,
    opportunityId = "70000000-0000-4000-8000-000000000001",
    artworkStatus = "approved",
    lookupError = null,
    opportunityLookupError = null,
    opportunityMissing = false,
    rpcError = null,
    rpcData = [{ authoritative_placement_id: "80000000-0000-4000-8000-000000000001", campaign_id: "50000000-0000-4000-8000-000000000001", artwork_status: "print_ready" }],
  }: { role?: string; membershipId?: string; placementAssignedMembershipId?: string; opportunityAssignedMembershipId?: string; opportunityId?: string; artworkStatus?: string; lookupError?: unknown; opportunityLookupError?: unknown; opportunityMissing?: boolean; rpcError?: unknown; rpcData?: unknown } = {}) {
    const rpc = vi.fn((name: string) => name === "get_artwork_placement_context"
      ? Promise.resolve({
        data: lookupError || opportunityLookupError || opportunityMissing ? [] : [{
          placement_id: "80000000-0000-4000-8000-000000000001",
          campaign_id: "50000000-0000-4000-8000-000000000001",
          artwork_status: artworkStatus,
          placement_assigned_membership_id: placementAssignedMembershipId,
          opportunity_assigned_membership_id: opportunityAssignedMembershipId,
        }],
        error: lookupError ?? opportunityLookupError,
      })
      : Promise.resolve({ data: rpcData, error: rpcError }));
    const placementMaybeSingle = vi.fn().mockResolvedValue({
      data: lookupError ? null : {
        id: "80000000-0000-4000-8000-000000000001",
        campaign_id: "50000000-0000-4000-8000-000000000001",
        artwork_status: artworkStatus,
        assigned_membership_id: placementAssignedMembershipId,
        opportunity_id: opportunityId,
      },
      error: lookupError,
    });
    const opportunityMaybeSingle = vi.fn().mockResolvedValue({
      data: opportunityLookupError || opportunityMissing ? null : { assigned_membership_id: opportunityAssignedMembershipId },
      error: opportunityLookupError,
    });
    const placementEqPlacement = vi.fn(() => ({ maybeSingle: placementMaybeSingle }));
    const placementEqOrganization = vi.fn(() => ({ eq: placementEqPlacement }));
    const placementSelect = vi.fn(() => ({ eq: placementEqOrganization }));
    const opportunityEqOpportunity = vi.fn(() => ({ maybeSingle: opportunityMaybeSingle }));
    const opportunityEqOrganization = vi.fn(() => ({ eq: opportunityEqOpportunity }));
    const opportunitySelect = vi.fn(() => ({ eq: opportunityEqOrganization }));
    const mutations = { insert: vi.fn(), update: vi.fn(), upsert: vi.fn(), delete: vi.fn() };
    const from = vi.fn((table: string) => ({ select: table === "opportunities" ? opportunitySelect : placementSelect, ...mutations }));

    mocks.context.mockResolvedValue({
      supabase: { from, rpc },
      organizationId: "20000000-0000-4000-8000-000000000001",
      membership: { id: membershipId, role },
    });

    return { from, rpc, opportunityEqOrganization, opportunityEqOpportunity, mutations };
  }

  it("returns validation failure without loading context", async () => {
    const state = await transitionArtwork({}, artworkForm({ placementId: "bad" }));

    expect(state.message).toBe("Invalid artwork status request.");
    expect(state.errors?.placementId).toBeTruthy();
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("blocks the generic approved-to-print-ready release bypass before context lookup", async () => {
    const { rpc } = arrangeContext();

    const state = await transitionArtwork(
      {},
      artworkForm({ status: "print_ready" }),
    );

    expect(state).toEqual({
      message: "Use the print-ready release workflow to release approved artwork.",
    });
    expect(mocks.context).not.toHaveBeenCalled();
    expect(rpc).not.toHaveBeenCalled();
  });

  it("does not permit dedicated workflow edges through the generic action", async () => {
    const { rpc } = arrangeContext({ artworkStatus: "not_requested" });

    const state = await transitionArtwork({}, artworkForm({ status: "requested" }));

    expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it.each(["revision_required", "approved"])(
    "blocks the generic received-to-%s review bypass before context lookup",
    async (status) => {
      const state = await transitionArtwork({}, artworkForm({ status }));

      expect(state).toEqual({
        message: "Use the artwork review workflow to review received artwork.",
      });
      expect(mocks.context).not.toHaveBeenCalled();
    },
  );

  it("denies unauthorized non-release transitions before the RPC", async () => {
    const { rpc } = arrangeContext({
      role: "finance",
      artworkStatus: "not_requested",
    });

    const state = await transitionArtwork(
      {},
      artworkForm({ status: "requested" }),
    );

    expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it("does not load assignment context for a generic review-edge bypass", async () => {
    arrangeContext({ role: "salesperson" });

    const state = await transitionArtwork({}, artworkForm());

    expect(state).toEqual({
      message: "Use the artwork review workflow to review received artwork.",
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("does not broaden assignment when the linked opportunity is not in the active organization", async () => {
    const { rpc } = arrangeContext({
      role: "salesperson",
      membershipId: "30000000-0000-4000-8000-000000000010",
      placementAssignedMembershipId: "30000000-0000-4000-8000-000000000003",
      opportunityMissing: true,
      artworkStatus: "not_requested",
    });

    const state = await transitionArtwork(
      {},
      artworkForm({ status: "requested" }),
    );

    expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  const requestForm = (overrides: Record<string, string | undefined> = {}) => {
    const form = new FormData();
    Object.entries({
      placementId: "80000000-0000-4000-8000-000000000001",
      requirementSummary: "  Send front and back print assets  ",
      requiredAssetCount: "2",
      dueAt: "2020-01-01T00:00:00Z",
      ...overrides,
    }).forEach(([key, value]) => { if (value !== undefined) form.set(key, value); });
    return form;
  };

  const roleCases = [
    ["owner", "30000000-0000-4000-8000-000000000001", "30000000-0000-4000-8000-000000000001", "30000000-0000-4000-8000-000000000009"],
    ["administrator", "30000000-0000-4000-8000-000000000002", "30000000-0000-4000-8000-000000000009", "30000000-0000-4000-8000-000000000010"],
    ["sales_manager", "30000000-0000-4000-8000-000000000003", "30000000-0000-4000-8000-000000000009", "30000000-0000-4000-8000-000000000010"],
    ["designer", "30000000-0000-4000-8000-000000000004", "30000000-0000-4000-8000-000000000009", "30000000-0000-4000-8000-000000000010"],
    ["salesperson", "30000000-0000-4000-8000-000000000005", "30000000-0000-4000-8000-000000000005", "30000000-0000-4000-8000-000000000010"],
    ["salesperson", "30000000-0000-4000-8000-000000000006", "30000000-0000-4000-8000-000000000009", "30000000-0000-4000-8000-000000000006"],
  ] as const;

  describe("requestPlacementArtwork", () => {
    it.each(roleCases)("allows %s with matching request authorization parity", async (role, membershipId, placementAssignedMembershipId, opportunityAssignedMembershipId) => {
      const { rpc } = arrangeContext({ role, membershipId, placementAssignedMembershipId, opportunityAssignedMembershipId, rpcData: [{ artwork_package_id: "90000000-0000-4000-8000-000000000001", placement_id: "80000000-0000-4000-8000-000000000001", artwork_status: "requested", due_at: "2020-01-01T00:00:00Z" }] });

      await requestPlacementArtwork({}, requestForm());

      expect(rpc).toHaveBeenCalledTimes(2);
      expect(rpc).toHaveBeenCalledWith("request_placement_artwork", {
        p_org_id: "20000000-0000-4000-8000-000000000001",
        p_placement_id: "80000000-0000-4000-8000-000000000001",
        p_requirement_summary: "Send front and back print assets",
        p_required_asset_count: 2,
        p_due_at: "2020-01-01T00:00:00Z",
      });
    });

    it.each(["salesperson", "finance", "advertiser"])("denies %s before the request RPC", async (role) => {
      const { rpc } = arrangeContext({ role, membershipId: "30000000-0000-4000-8000-000000000099", placementAssignedMembershipId: "30000000-0000-4000-8000-000000000003", opportunityAssignedMembershipId: "30000000-0000-4000-8000-000000000004" });

      const state = await requestPlacementArtwork({}, requestForm());

      expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
      expect(rpc).toHaveBeenCalledTimes(1);
    });

    it("denies unresolved placements safely before the request RPC", async () => {
      const { rpc } = arrangeContext({ lookupError: null });
      rpc.mockResolvedValueOnce({ data: [], error: null });

      const state = await requestPlacementArtwork({}, requestForm());

      expect(state).toEqual({ message: "Invalid artwork status request." });
      expect(rpc).toHaveBeenCalledTimes(1);
    });

    it("does not call the request RPC for invalid payloads", async () => {
      const { rpc, from } = arrangeContext();

      const state = await requestPlacementArtwork({}, requestForm({ placementId: "bad" }));

      expect(state.message).toBe("Review the artwork request.");
      expect(from).not.toHaveBeenCalled();
      expect(rpc).not.toHaveBeenCalled();
    });

    it("does not request artwork, revalidate, or mutate directly when shared context denies an inactive profile", async () => {
      const redirectError = new Error("NEXT_REDIRECT");
      const rpc = vi.fn();
      const mutations = { insert: vi.fn(), update: vi.fn(), upsert: vi.fn(), delete: vi.fn() };
      mocks.context.mockRejectedValueOnce(redirectError);

      await expect(requestPlacementArtwork({}, requestForm())).rejects.toBe(redirectError);

      expect(mocks.createClient).not.toHaveBeenCalled();
      expect(rpc).not.toHaveBeenCalled();
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
      expect(mutations.insert).not.toHaveBeenCalled();
      expect(mutations.update).not.toHaveBeenCalled();
      expect(mutations.upsert).not.toHaveBeenCalled();
      expect(mutations.delete).not.toHaveBeenCalled();
    });

    it("revalidates only artwork and the affected campaign after a request succeeds", async () => {
      arrangeContext({ rpcData: [{ artwork_package_id: "90000000-0000-4000-8000-000000000001", placement_id: "80000000-0000-4000-8000-000000000001", artwork_status: "requested" }] });

      await expect(requestPlacementArtwork({}, requestForm())).resolves.toEqual({ success: true, message: "Artwork requested." });

      expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"], ["/campaigns/50000000-0000-4000-8000-000000000001"]]);
    });

    it("maps request RPC failures safely and does not revalidate", async () => {
      const { rpc } = arrangeContext({ rpcError: { message: "ARTWORK_PACKAGE_ALREADY_EXISTS secret detail" } });
      const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

      const state = await requestPlacementArtwork({}, requestForm());

      expect(state.message).toBe("Artwork has already been requested for this placement.");
      expect(rpc).toHaveBeenCalledTimes(2);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
      consoleError.mockRestore();
    });

    it("does not directly mutate artwork tables during request", async () => {
      const { mutations } = arrangeContext({ rpcData: [{ artwork_package_id: "90000000-0000-4000-8000-000000000001", placement_id: "80000000-0000-4000-8000-000000000001", artwork_status: "requested" }] });

      await requestPlacementArtwork({}, requestForm());

      expect(mutations.insert).not.toHaveBeenCalled();
      expect(mutations.update).not.toHaveBeenCalled();
      expect(mutations.upsert).not.toHaveBeenCalled();
      expect(mutations.delete).not.toHaveBeenCalled();
    });
  });

});

describe("confirmReservedPlacement", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const placementId = "80000000-0000-4000-8000-000000000001";
  const campaignId = "50000000-0000-4000-8000-000000000001";
  const slotId = "60000000-0000-4000-8000-000000000001";
  const operationId = "90000000-0000-4000-8000-000000000001";
  const resultRow = {
    placement_id: placementId,
    campaign_id: campaignId,
    campaign_slot_id: slotId,
    previous_placement_status: "reserved",
    current_placement_status: "confirmed",
    previous_slot_status: "reserved",
    current_slot_status: "sold",
    placement_confirmation_id: "70000000-0000-4000-8000-000000000001",
    confirmed_at: "2026-08-17T12:00:00.000Z",
    replayed: false,
  };

  beforeEach(() => vi.clearAllMocks());

  function arrange(data: unknown = [resultRow], role = "owner") {
    const rpc = vi.fn().mockResolvedValue({ data, error: null });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { id: "30000000-0000-4000-8000-000000000001", role },
    });
    return rpc;
  }

  it("calls only the existing authoritative confirmation RPC and revalidates every affected view", async () => {
    const rpc = arrange();

    await expect(confirmReservedPlacement({ placementId, operationId })).resolves.toEqual({
      ok: true,
      message: "Sale confirmed.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("confirm_reserved_placement", {
      p_org_id: organizationId,
      p_placement_id: placementId,
      p_operation_id: operationId,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([
      [`/campaigns/${campaignId}`],
      ["/campaigns"],
      ["/payments"],
      ["/dashboard"],
    ]);
  });

  it("rejects invalid input and unauthorized UI roles without calling the database", async () => {
    let rpc = arrange();
    await expect(confirmReservedPlacement({ placementId: "bad", operationId })).resolves.toMatchObject({
      ok: false,
      refreshRecommended: false,
    });
    expect(rpc).not.toHaveBeenCalled();

    rpc = arrange([resultRow], "finance");
    await expect(confirmReservedPlacement({ placementId, operationId })).resolves.toEqual({
      ok: false,
      message: "You are not authorized to confirm this sale.",
      refreshRecommended: false,
    });
    expect(rpc).not.toHaveBeenCalled();
  });

  it.each([
    ["PLACEMENT_CONFIRMATION_PAYMENT_NOT_SATISFIED", "Confirm Sale is available after the full payment requirement is satisfied."],
    ["PLACEMENT_CONFIRMATION_FINANCIAL_EVIDENCE_CONFLICT", "Financial evidence needs administrative review before this sale can be confirmed."],
    ["PLACEMENT_CONFIRMATION_NOT_AUTHORIZED", "You are no longer authorized to confirm this sale."],
    ["PLACEMENT_CONFIRMATION_RELATIONSHIP_CONFLICT", "The reservation changed and can no longer be confirmed from this view."],
  ])("maps %s to safe business guidance", async (token, safeMessage) => {
    const rpc = vi.fn().mockResolvedValue({
      data: null,
      error: { code: "55000", message: token, details: "secret constraint" },
    });
    mocks.context.mockResolvedValue({
      supabase: { rpc }, organizationId, membership: { role: "owner" },
    });

    const result = await confirmReservedPlacement({ placementId, operationId });

    expect(result).toEqual({ ok: false, message: safeMessage, refreshRecommended: true });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("fails closed on malformed or extra authoritative result fields", async () => {
    arrange([{ ...resultRow, internal_state: "secret" }]);
    await expect(confirmReservedPlacement({ placementId, operationId })).resolves.toEqual({
      ok: false,
      message: "The sale changed but its authoritative result was unavailable.",
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });
});

describe("controlled financial actions", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const operationId = "21000000-0000-4000-8000-000000000001";
  const advertiserId = "22000000-0000-4000-8000-000000000001";
  const placementId = "23000000-0000-4000-8000-000000000001";
  const requirementId = "24000000-0000-4000-8000-000000000001";
  const receiptId = "25000000-0000-4000-8000-000000000001";
  const clearanceId = "26000000-0000-4000-8000-000000000001";
  const allocationId = "27000000-0000-4000-8000-000000000001";
  const reversalId = "28000000-0000-4000-8000-000000000001";
  const waiverId = "29000000-0000-4000-8000-000000000001";
  const occurredAt = "2026-07-30T12:00:00.000Z";

  beforeEach(() => vi.clearAllMocks());

  function arrangeFinancial(data: unknown, error: unknown = null) {
    const rpc = vi.fn().mockResolvedValue({ data, error });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: { role: "finance" },
    });
    return rpc;
  }

  it("establishes a placement requirement using only trusted organization context", async () => {
    const rpc = arrangeFinancial([{
      payment_requirement_id: requirementId,
      placement_id: placementId,
      required_amount_cents: 50000,
      currency: "USD",
      requirement_basis: "full_sale_price",
      replayed: false,
    }]);

    await expect(
      ensurePlacementPaymentRequirement({ placementId }),
    ).resolves.toEqual({
      ok: true,
      message: "Payment requirement established.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(rpc).toHaveBeenCalledWith(
      "ensure_placement_payment_requirement",
      { p_org_id: organizationId, p_placement_id: placementId },
    );
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/payments");
  });

  it("records the full bigint receipt amount as a canonical base-10 string", async () => {
    const rpc = arrangeFinancial([{
      receipt_id: receiptId,
      advertiser_id: advertiserId,
      gross_amount_cents: "9223372036854775807",
      currency: "USD",
      payment_method: "ach",
      received_at: occurredAt,
      cleared: false,
      replayed: false,
    }]);

    await expect(recordPaymentReceipt({
      operationId,
      advertiserId,
      grossAmount: " 92233720368547758.07 ",
      currency: "USD",
      receivedAt: occurredAt,
      paymentMethod: "ach",
      reference: "  bank trace  ",
    })).resolves.toMatchObject({ ok: true, replayed: false });

    expect(rpc).toHaveBeenCalledWith("record_payment_receipt", {
      p_org_id: organizationId,
      p_operation_id: operationId,
      p_advertiser_id: advertiserId,
      p_gross_amount_cents: "9223372036854775807",
      p_currency: "USD",
      p_received_at: occurredAt,
      p_payment_method: "ach",
      p_reference: "bank trace",
    });
  });

  it("clears a receipt and normalizes an omitted clearance reference to null", async () => {
    const rpc = arrangeFinancial([{
      receipt_clearance_id: clearanceId,
      receipt_id: receiptId,
      gross_amount_cents: 10050,
      currency: "USD",
      cleared_at: occurredAt,
      replayed: true,
    }]);

    await expect(clearPaymentReceipt({
      receiptId,
      clearedAt: occurredAt,
    })).resolves.toEqual({
      ok: true,
      message: "This payment receipt was already cleared.",
      replayed: true,
      refreshRecommended: true,
    });
    expect(rpc).toHaveBeenCalledWith("clear_payment_receipt", {
      p_org_id: organizationId,
      p_receipt_id: receiptId,
      p_cleared_at: occurredAt,
      p_clearance_reference: null,
    });
  });

  it("allocates a receipt using string-only cents conversion", async () => {
    const rpc = arrangeFinancial([{
      payment_allocation_id: allocationId,
      receipt_id: receiptId,
      payment_requirement_id: requirementId,
      placement_id: placementId,
      allocated_amount_cents: 10050,
      currency: "USD",
      receipt_cleared: true,
      replayed: false,
    }]);

    await expect(allocatePaymentReceiptToPlacement({
      operationId,
      receiptId,
      placementId,
      allocatedAmount: "100.5",
    })).resolves.toMatchObject({ ok: true, replayed: false });
    expect(rpc).toHaveBeenCalledWith(
      "allocate_payment_receipt_to_placement",
      {
        p_org_id: organizationId,
        p_operation_id: operationId,
        p_receipt_id: receiptId,
        p_placement_id: placementId,
        p_allocated_amount_cents: "10050",
      },
    );
  });

  it("records a normalized allocation reversal", async () => {
    const rpc = arrangeFinancial([{
      reversal_id: reversalId,
      payment_allocation_id: allocationId,
      reversal_type: "refund",
      reversal_amount_cents: 1,
      currency: "USD",
      effective_at: occurredAt,
      replayed: false,
    }]);

    await expect(recordPaymentAllocationReversal({
      operationId,
      paymentAllocationId: allocationId,
      reversalType: "refund",
      reversalAmount: "0.01",
      effectiveAt: occurredAt,
      reason: "  Duplicate payment  ",
    })).resolves.toMatchObject({ ok: true, replayed: false });
    expect(rpc).toHaveBeenCalledWith(
      "record_payment_allocation_reversal",
      {
        p_org_id: organizationId,
        p_operation_id: operationId,
        p_payment_allocation_id: allocationId,
        p_reversal_type: "refund",
        p_reversal_amount_cents: "1",
        p_effective_at: occurredAt,
        p_reason: "Duplicate payment",
      },
    );
  });

  it("waives a requirement with an idempotent operation identifier", async () => {
    const rpc = arrangeFinancial([{
      waiver_id: waiverId,
      payment_requirement_id: requirementId,
      placement_id: placementId,
      required_amount_cents: 50000,
      currency: "USD",
      replayed: false,
    }]);

    await expect(waivePlacementPaymentRequirement({
      operationId,
      placementId,
      reason: "  Contractual exception  ",
    })).resolves.toMatchObject({ ok: true, replayed: false });
    expect(rpc).toHaveBeenCalledWith(
      "waive_placement_payment_requirement",
      {
        p_org_id: organizationId,
        p_operation_id: operationId,
        p_placement_id: placementId,
        p_reason: "Contractual exception",
      },
    );
  });

  it.each([
    ["receipt zero", () => recordPaymentReceipt({ operationId, advertiserId, grossAmount: "0", currency: "USD", receivedAt: occurredAt, paymentMethod: "cash" })],
    ["receipt number", () => recordPaymentReceipt({ operationId, advertiserId, grossAmount: 1 as unknown as string, currency: "USD", receivedAt: occurredAt, paymentMethod: "cash" })],
    ["allocation plus sign", () => allocatePaymentReceiptToPlacement({ operationId, receiptId, placementId, allocatedAmount: "+1" })],
    ["allocation exponent", () => allocatePaymentReceiptToPlacement({ operationId, receiptId, placementId, allocatedAmount: "1e2" })],
    ["reversal too precise", () => recordPaymentAllocationReversal({ operationId, paymentAllocationId: allocationId, reversalType: "refund", reversalAmount: "1.001", effectiveAt: occurredAt, reason: "Correction" })],
    ["reversal above bigint", () => recordPaymentAllocationReversal({ operationId, paymentAllocationId: allocationId, reversalType: "refund", reversalAmount: "92233720368547758.08", effectiveAt: occurredAt, reason: "Correction" })],
  ])("rejects invalid monetary input before trusted context: %s", async (_label, invoke) => {
    const result = await invoke();
    expect(result.ok).toBe(false);
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("strictly rejects browser-supplied organization and actor fields", async () => {
    const result = await recordPaymentReceipt({
      operationId,
      advertiserId,
      grossAmount: "1.00",
      currency: "USD",
      receivedAt: occurredAt,
      paymentMethod: "cash",
      organizationId: "attacker",
      actorMembershipId: "attacker",
    } as Parameters<typeof recordPaymentReceipt>[0]);

    expect(result.ok).toBe(false);
    expect(JSON.stringify(result)).not.toContain("organizationId");
    expect(JSON.stringify(result)).not.toContain("actorMembershipId");
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("maps an exact over-allocation error without exposing database details", async () => {
    arrangeFinancial(null, {
      code: "23514",
      message: "PAYMENT_RECEIPT_OVERALLOCATED",
      details: "secret available balance",
      hint: "secret receipt",
    });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await allocatePaymentReceiptToPlacement({
      operationId,
      receiptId,
      placementId,
      allocatedAmount: "10.00",
    });

    expect(result).toEqual({
      ok: false,
      message: "The allocation exceeds the receipt amount still available.",
      refreshRecommended: true,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("keeps near-miss database tokens generic", async () => {
    arrangeFinancial(null, {
      code: "23514",
      message: "PAYMENT_RECEIPT_OVERALLOCATED secret",
    });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await allocatePaymentReceiptToPlacement({
      operationId,
      receiptId,
      placementId,
      allocatedAmount: "10.00",
    });

    expect(result).toEqual({
      ok: false,
      message: "The financial transaction could not be completed.",
      refreshRecommended: false,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    consoleError.mockRestore();
  });

  it("rejects an untrusted or malformed authoritative RPC row", async () => {
    arrangeFinancial([{
      receipt_id: receiptId,
      advertiser_id: advertiserId,
      gross_amount_cents: 100,
      currency: "USD",
      payment_method: "cash",
      received_at: occurredAt,
      cleared: false,
      replayed: false,
      unexpected: "secret",
    }]);

    const result = await recordPaymentReceipt({
      operationId,
      advertiserId,
      grossAmount: "1",
      currency: "USD",
      receivedAt: occurredAt,
      paymentMethod: "cash",
    });

    expect(result).toEqual({
      ok: false,
      message: "The recorded payment receipt could not be verified.",
      refreshRecommended: true,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });
});

describe("createArtworkAssetAccess", () => {
  const actorUserId = "10000000-0000-4000-8000-000000000001";
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const placementId = "80000000-0000-4000-8000-000000000001";
  const artworkAssetId = "82000000-0000-4000-8000-000000000001";
  const validInput = {
    placementId,
    artworkAssetId,
    accessMode: "download" as const,
  };

  beforeEach(() => {
    vi.clearAllMocks();
  });

  function arrange({
    rpcData = [{
      artwork_asset_id: artworkAssetId,
      storage_bucket: "private-artwork",
      storage_object_path: "organizations/internal/proof.pdf",
      original_filename: "proof.pdf",
      mime_type: "application/pdf",
      byte_size: 2048,
      effective_access_mode: "download",
    }],
    rpcError = null,
    signedData = {
      signedUrl: "https://signed.example/object?token=opaque",
    },
    signedError = null,
  }: {
    rpcData?: unknown;
    rpcError?: unknown;
    signedData?: unknown;
    signedError?: unknown;
  } = {}) {
    const resolverRpc = vi.fn().mockResolvedValue({
      data: rpcData,
      error: rpcError,
    });
    const userRpc = vi.fn();
    const createSignedUrl = vi.fn().mockResolvedValue({
      data: signedData,
      error: signedError,
    });
    const from = vi.fn().mockReturnValue({ createSignedUrl });

    mocks.context.mockResolvedValue({
      supabase: { rpc: userRpc },
      user: { id: actorUserId },
      organizationId,
      membership: {
        id: "30000000-0000-4000-8000-000000000001",
        role: "owner",
      },
    });
    mocks.createStorageAdminClient.mockReturnValue({
      rpc: resolverRpc,
      storage: { from },
    });

    return { resolverRpc, userRpc, from, createSignedUrl };
  }

  it("derives organization, calls only the resolver, and signs a fixed-lifetime forced download", async () => {
    const { resolverRpc, userRpc, from, createSignedUrl } = arrange();

    await expect(createArtworkAssetAccess(validInput)).resolves.toEqual({
      ok: true,
      message: "Secure artwork link created.",
      url: "https://signed.example/object?token=opaque",
      effectiveAccessMode: "download",
      filename: "proof.pdf",
      mimeType: "application/pdf",
      expiresInSeconds: 60,
    });

    expect(resolverRpc).toHaveBeenCalledTimes(1);
    expect(resolverRpc).toHaveBeenCalledWith("resolve_artwork_asset_access", {
      p_actor_user_id: actorUserId,
      p_org_id: organizationId,
      p_placement_id: placementId,
      p_artwork_asset_id: artworkAssetId,
      p_access_mode: "download",
    });
    expect(userRpc).not.toHaveBeenCalled();
    expect(from).toHaveBeenCalledWith("private-artwork");
    expect(createSignedUrl).toHaveBeenCalledWith(
      "organizations/internal/proof.pdf",
      60,
      { download: "proof.pdf" },
    );
  });

  it.each([
    ["image/png", "proof.png"],
    ["image/jpeg", "proof.jpg"],
    ["image/webp", "proof.webp"],
    ["application/pdf", "proof.pdf"],
  ])("permits trusted inline access for %s without download disposition", async (mimeType, filename) => {
    const { createSignedUrl } = arrange({
      rpcData: [{
        artwork_asset_id: artworkAssetId,
        storage_bucket: "private-artwork",
        storage_object_path: "trusted/object",
        original_filename: filename,
        mime_type: mimeType,
        byte_size: 10,
        effective_access_mode: "inline",
      }],
    });

    const result = await createArtworkAssetAccess({
      ...validInput,
      accessMode: "inline",
    });

    expect(result).toMatchObject({
      ok: true,
      effectiveAccessMode: "inline",
      mimeType,
    });
    expect(createSignedUrl).toHaveBeenCalledWith("trusted/object", 60);
  });

  it("forces SVG download when the trusted resolver downgrades requested inline access", async () => {
    const { createSignedUrl } = arrange({
      rpcData: [{
        artwork_asset_id: artworkAssetId,
        storage_bucket: "private-artwork",
        storage_object_path: "trusted/vector.svg",
        original_filename: "vector.svg",
        mime_type: "image/svg+xml",
        byte_size: 10,
        effective_access_mode: "download",
      }],
    });

    const result = await createArtworkAssetAccess({
      ...validInput,
      accessMode: "inline",
    });

    expect(result).toMatchObject({
      ok: true,
      effectiveAccessMode: "download",
      mimeType: "image/svg+xml",
    });
    expect(createSignedUrl).toHaveBeenCalledWith(
      "trusted/vector.svg",
      60,
      { download: "vector.svg" },
    );
  });

  it.each([
    ["invalid placement", { ...validInput, placementId: "bad" }],
    ["invalid asset", { ...validInput, artworkAssetId: "bad" }],
    ["unsupported mode", { ...validInput, accessMode: "preview" }],
    ["browser actor", { ...validInput, actorUserId: "attacker" }],
    ["browser organization", { ...validInput, organizationId: "attacker" }],
    ["browser bucket", { ...validInput, bucket: "attacker" }],
    ["browser path", { ...validInput, objectPath: "attacker" }],
    ["browser lifetime", { ...validInput, expiresInSeconds: 86400 }],
  ])("strictly rejects %s before loading trusted context", async (_label, input) => {
    await expect(
      createArtworkAssetAccess(input as typeof validInput),
    ).resolves.toEqual({
      ok: false,
      message: "The artwork access request is invalid.",
    });
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.createStorageAdminClient).not.toHaveBeenCalled();
  });

  it("sanitizes the trusted filename before requesting download disposition", async () => {
    const { createSignedUrl } = arrange({
      rpcData: [{
        artwork_asset_id: artworkAssetId,
        storage_bucket: "private-artwork",
        storage_object_path: "trusted/proof.pdf",
        original_filename: "..\\folder/\r\n\"proof\".pdf",
        mime_type: "application/pdf",
        byte_size: 10,
        effective_access_mode: "download",
      }],
    });

    const result = await createArtworkAssetAccess(validInput);

    expect(result).toMatchObject({
      ok: true,
      filename: "_folder____proof_.pdf",
    });
    expect(createSignedUrl).toHaveBeenCalledWith(
      "trusted/proof.pdf",
      60,
      { download: "_folder____proof_.pdf" },
    );
  });

  it.each([
    ["missing row", null],
    ["multiple rows", [{}, {}]],
    ["wrong asset", [{
      artwork_asset_id: "82000000-0000-4000-8000-000000000099",
      storage_bucket: "private",
      storage_object_path: "path",
      original_filename: "proof.pdf",
      mime_type: "application/pdf",
      byte_size: 1,
      effective_access_mode: "download",
    }]],
    ["unknown MIME", [{
      artwork_asset_id: artworkAssetId,
      storage_bucket: "private",
      storage_object_path: "path",
      original_filename: "proof.txt",
      mime_type: "text/plain",
      byte_size: 1,
      effective_access_mode: "download",
    }]],
    ["unsafe inline SVG", [{
      artwork_asset_id: artworkAssetId,
      storage_bucket: "private",
      storage_object_path: "path",
      original_filename: "proof.svg",
      mime_type: "image/svg+xml",
      byte_size: 1,
      effective_access_mode: "inline",
    }]],
  ])("rejects malformed trusted result: %s", async (_label, rpcData) => {
    arrange({ rpcData });

    await expect(createArtworkAssetAccess(validInput)).resolves.toEqual({
      ok: false,
      message: "A secure artwork link could not be created.",
    });
    expect(mocks.createStorageAdminClient).toHaveBeenCalledTimes(1);
    expect(mocks.createStorageAdminClient.mock.results[0]?.value.storage.from)
      .not.toHaveBeenCalled();
  });

  it.each([
    ["missing URL", null, null],
    ["empty URL", { signedUrl: "" }, null],
    ["non-string URL", { signedUrl: 42 }, null],
    ["Storage failure", null, { name: "StorageError", message: "secret" }],
  ])("handles %s without leaking the Storage response", async (_label, signedData, signedError) => {
    arrange({ signedData, signedError });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createArtworkAssetAccess(validInput);

    expect(result).toEqual({
      ok: false,
      message: "A secure artwork link could not be created.",
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    consoleError.mockRestore();
  });

  it.each([
    ["28000", "AUTH_REQUIRED", "You are no longer authorized to access this artwork."],
    ["42501", "NOT_AUTHORIZED", "You are no longer authorized to access this artwork."],
    ["22023", "PLACEMENT_NOT_FOUND", "The artwork asset is no longer available."],
    ["55000", "PLACEMENT_CANCELED", "The artwork asset is no longer available."],
    ["22023", "ARTWORK_ASSET_NOT_FOUND", "The artwork asset is no longer available."],
    ["55000", "ARTWORK_ASSET_STATE_CONFLICT", "The artwork asset is no longer available."],
    ["22023", "ARTWORK_ASSET_ACCESS_INVALID", "The artwork access request is invalid."],
    ["55000", "ARTWORK_UPLOAD_NOT_FOUND", "The artwork file could not be verified."],
    ["55000", "ARTWORK_UPLOAD_METADATA_MISMATCH", "The artwork file did not match its recorded metadata."],
  ])("maps exact SQLSTATE/token pair %s/%s", async (code, message, expected) => {
    arrange({ rpcData: null, rpcError: { code, message } });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    await expect(createArtworkAssetAccess(validInput)).resolves.toEqual({
      ok: false,
      message: expected,
    });
    expect(mocks.createStorageAdminClient).toHaveBeenCalledTimes(1);
    consoleError.mockRestore();
  });

  it.each([
    ["wrong SQLSTATE", { code: "XX000", message: "NOT_AUTHORIZED" }],
    ["token suffix", { code: "42501", message: "NOT_AUTHORIZED secret" }],
    ["leading whitespace", { code: "42501", message: " NOT_AUTHORIZED" }],
    ["trailing whitespace", { code: "42501", message: "NOT_AUTHORIZED " }],
    ["resolver execute denial", {
      code: "42501",
      message: "permission denied for function resolve_artwork_asset_access",
    }],
    ["missing code", { message: "NOT_AUTHORIZED" }],
    ["non-object", "NOT_AUTHORIZED"],
  ])("keeps malformed database error generic: %s", async (_label, rpcError) => {
    arrange({ rpcData: null, rpcError });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createArtworkAssetAccess(validInput);

    expect(result).toEqual({
      ok: false,
      message: "A secure artwork link could not be created.",
    });
    expect(JSON.stringify(result)).not.toContain("private-artwork");
    expect(JSON.stringify(result)).not.toContain("organizations/internal");
    consoleError.mockRestore();
  });

  it("returns only safe browser fields and never returns the locator", async () => {
    arrange();

    const result = await createArtworkAssetAccess(validInput);
    const keys = Object.keys(result).sort();

    expect(keys).toEqual([
      "effectiveAccessMode",
      "expiresInSeconds",
      "filename",
      "message",
      "mimeType",
      "ok",
      "url",
    ]);
    expect(JSON.stringify(result)).not.toContain("private-artwork");
    expect(JSON.stringify(result)).not.toContain(
      "organizations/internal/proof.pdf",
    );
    expect(JSON.stringify(result)).not.toContain(organizationId);
    expect(JSON.stringify(result)).not.toContain(artworkAssetId);
  });

  it("keeps a missing service-role configuration failure generic", async () => {
    arrange();
    mocks.createStorageAdminClient.mockImplementation(() => {
      throw new Error("STORAGE_ADMIN_CONFIGURATION_MISSING");
    });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createArtworkAssetAccess(validInput);

    expect(result).toEqual({
      ok: false,
      message: "A secure artwork link could not be created.",
    });
    expect(JSON.stringify(result)).not.toContain("service role");
    consoleError.mockRestore();
  });

  it("keeps a thrown signed-URL SDK exception generic", async () => {
    const { createSignedUrl } = arrange();
    createSignedUrl.mockRejectedValueOnce(new Error("private Storage detail"));
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createArtworkAssetAccess(validInput);

    expect(result).toEqual({
      ok: false,
      message: "A secure artwork link could not be created.",
    });
    expect(JSON.stringify(result)).not.toContain("private Storage detail");
    consoleError.mockRestore();
  });
});

describe("artwork asset access primitives", () => {
  it("keeps the production signed URL lifetime fixed at exactly 60 seconds", () => {
    expect(ARTWORK_ASSET_ACCESS_EXPIRES_IN_SECONDS).toBe(60);
  });

  it.each([
    ["parent path", "../secret.pdf", "_secret.pdf"],
    ["Windows parent path", "..\\secret.pdf", "_secret.pdf"],
    ["POSIX absolute path", "/private/secret.pdf", "_private_secret.pdf"],
    ["absolute path", "C:\\private\\secret.pdf", "C__private_secret.pdf"],
    ["control characters", "bad\u0000\u0007name.pdf", "bad__name.pdf"],
    ["CR/LF", "bad\r\nname.pdf", "bad__name.pdf"],
    ["quotes", "\"proof\".pdf", "_proof_.pdf"],
    ["semicolon", "proof;name.pdf", "proof_name.pdf"],
    ["slashes", "dir/name\\proof.pdf", "dir_name_proof.pdf"],
    ["reserved name", "CON.txt", "_CON.txt"],
    ["unsafe-only fallback", "<>:\"/\\|?*;", "artwork"],
    ["empty fallback", "", "artwork"],
    ["multiple extensions", "campaign.final.print.pdf", "campaign.final.print.pdf"],
    ["Unicode", "設計 最終版.pdf", "設計 最終版.pdf"],
    ["no extension", "final artwork", "final artwork"],
  ])("sanitizes %s", (_label, input, expected) => {
    const result = safeArtworkDownloadFilename(input);

    expect(result).toBe(expected);
    expect(result).not.toMatch(/[\u0000-\u001f\u007f-\u009f/\\<>:"|?*;]/);
    expect(result.length).toBeGreaterThan(0);
  });

  it("bounds a very long base name while preserving safe extensions", () => {
    const result = safeArtworkDownloadFilename(`${"a".repeat(300)}.tar.gz`);

    expect(Array.from(result)).toHaveLength(100);
    expect(result.endsWith(".tar.gz")).toBe(true);
  });
});

describe("artwork asset upload actions", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const placementId = "80000000-0000-4000-8000-000000000001";
  const intakeId = "81000000-0000-4000-8000-000000000001";
  const reservationInput = {
    placementId,
    assetRole: "front_panel",
    originalFilename: "front.png",
    expectedMimeType: "image/png",
    expectedByteSize: 2048,
  };

  beforeEach(() => {
    vi.clearAllMocks();
  });

  function arrangeRpc(data: unknown, error: unknown = null) {
    const rpc = vi.fn().mockResolvedValue({ data, error });
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      membership: {
        id: "30000000-0000-4000-8000-000000000001",
        role: "owner",
      },
    });
    return rpc;
  }

  it("derives organization and sends exact metadata-only reservation arguments", async () => {
    const rpc = arrangeRpc([{
      intake_id: intakeId,
      storage_bucket: "artwork-assets",
      storage_object_path: `organizations/${organizationId}/artwork-intakes/${intakeId}`,
    }]);

    await expect(reserveArtworkAssetUpload(reservationInput)).resolves.toEqual({
      success: true,
      intakeId,
      bucket: "artwork-assets",
      objectPath: `organizations/${organizationId}/artwork-intakes/${intakeId}`,
    });

    expect(rpc).toHaveBeenCalledWith("reserve_artwork_asset_intake", {
      p_org_id: organizationId,
      p_placement_id: placementId,
      p_asset_role: "front_panel",
      p_original_filename: "front.png",
      p_expected_mime_type: "image/png",
      p_expected_byte_size: 2048,
      p_metadata: {},
    });
    expect(JSON.stringify(rpc.mock.calls)).not.toContain("membership");
    expect(JSON.stringify(rpc.mock.calls)).not.toContain("user_id");
  });

  it.each([
    ["SVG", { expectedMimeType: "image/svg+xml" }],
    ["case-variant MIME", { expectedMimeType: "IMAGE/PNG" }],
    ["loose size", { expectedByteSize: "2048" }],
    ["file payload", { file: { name: "front.png" } }],
    ["browser organization", { organizationId: "attacker-org" }],
  ])("rejects %s before loading trusted context", async (_label, extra) => {
    const input = { ...reservationInput, ...extra };

    const result = await reserveArtworkAssetUpload(
      input as typeof reservationInput,
    );

    expect(result.success).not.toBe(true);
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("returns bucket and path only from the trusted RPC result", async () => {
    const rpc = arrangeRpc([{
      intake_id: intakeId,
      storage_bucket: "server-bucket",
      storage_object_path: "server/path",
    }]);

    const result = await reserveArtworkAssetUpload({
      ...reservationInput,
    });

    expect(result).toMatchObject({
      bucket: "server-bucket",
      objectPath: "server/path",
    });
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it("finalizes with only trusted organization and intake ID", async () => {
    const rpc = arrangeRpc([{
      intake_id: intakeId,
      status: "uploaded",
      uploaded_byte_size: 2048,
      uploaded_mime_type: "image/png",
    }]);

    await expect(finalizeArtworkAssetUpload({ intakeId })).resolves.toEqual({
      success: true,
      message: "Artwork asset uploaded securely.",
    });

    expect(rpc).toHaveBeenCalledWith("finalize_artwork_asset_intake", {
      p_org_id: organizationId,
      p_intake_id: intakeId,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it("abandons with only trusted organization and intake ID", async () => {
    const rpc = arrangeRpc([{ intake_id: intakeId, status: "abandoned" }]);

    await expect(abandonArtworkAssetUpload({ intakeId })).resolves.toEqual({
      success: true,
      message:
        "Reservation abandoned. Private upload cleanup may occur later.",
    });

    expect(rpc).toHaveBeenCalledWith("abandon_artwork_asset_intake", {
      p_org_id: organizationId,
      p_intake_id: intakeId,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it.each([
    ["ARTWORK_INTAKE_LIMIT_REACHED secret", "too many active"],
    ["PLACEMENT_CANCELED secret", "canceled placement"],
    ["ARTWORK_VERSION_STATE_CONFLICT secret", "workflow changed"],
    ["NOT_AUTHORIZED secret", "no longer authorized"],
  ])("maps reservation failure %s safely", async (databaseMessage, safeText) => {
    arrangeRpc(null, { code: "55000", message: databaseMessage });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await reserveArtworkAssetUpload(reservationInput);

    expect(result.success).not.toBe(true);
    if (!result.success) expect(result.message).toContain(safeText);
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    ["ARTWORK_UPLOAD_METADATA_MISMATCH secret", "did not match"],
    ["ARTWORK_UPLOAD_NOT_FOUND secret", "could not be verified"],
    ["ARTWORK_INTAKE_STATE_CONFLICT secret", "no longer active"],
    ["NOT_AUTHORIZED secret", "no longer authorized"],
  ])("maps finalization failure %s as definitive", async (databaseMessage, safeText) => {
    arrangeRpc(null, { code: "55000", message: databaseMessage });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await finalizeArtworkAssetUpload({ intakeId });

    expect(result.success).not.toBe(true);
    if (!result.success) {
      expect(result.retryable).toBe(false);
      expect(result.message).toContain(safeText);
    }
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("marks an interrupted finalization action as retryable", async () => {
    mocks.context.mockRejectedValueOnce(new TypeError("network secret"));
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await finalizeArtworkAssetUpload({ intakeId });

    expect(result).toEqual({
      message: "Verification was interrupted. Retry verification.",
      retryable: true,
      mayAbandon: false,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    consoleError.mockRestore();
  });

  it.each([
    finalizeArtworkAssetUpload,
    abandonArtworkAssetUpload,
  ])("rejects extra browser auth and object fields for an intake mutation", async (action) => {
    const result = await action({
      intakeId,
      organizationId: "attacker",
      bucket: "attacker",
      objectPath: "attacker",
    } as { intakeId: string });

    expect(result.success).not.toBe(true);
    expect(mocks.context).not.toHaveBeenCalled();
  });
});

describe("consumeArtworkAssetIntakesIntoVersion", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const placementId = "80000000-0000-4000-8000-000000000001";
  const campaignId = "50000000-0000-4000-8000-000000000001";
  const intakeId = (index: number) =>
    `81000000-0000-4000-8000-${String(index).padStart(12, "0")}`;
  const validInput = {
    placementId,
    intakeIds: [intakeId(2), intakeId(1)],
    submissionSource: "advertiser_supplied",
    notes: "  Final supplied artwork  ",
  };

  beforeEach(() => {
    vi.clearAllMocks();
  });

  function arrangeConsumption({
    rpcData = [{
      version_id: "91000000-0000-4000-8000-000000000001",
      version_number: 1,
      consumed_intake_count: 2,
      artwork_status: "received",
      replayed: false,
    }],
    rpcError = null,
    placement = { id: placementId, campaign_id: campaignId },
    placementError = null,
  }: {
    rpcData?: unknown;
    rpcError?: unknown;
    placement?: unknown;
    placementError?: unknown;
  } = {}) {
    const rpc = vi.fn((name: string) => name === "get_artwork_placement_context"
      ? Promise.resolve({
        data: placement && typeof placement === "object" ? [{
          placement_id: placementId,
          campaign_id: (placement as { campaign_id?: unknown }).campaign_id,
          artwork_status: "requested",
          placement_assigned_membership_id: "30000000-0000-4000-8000-000000000001",
          opportunity_assigned_membership_id: "30000000-0000-4000-8000-000000000002",
        }] : [],
        error: placementError,
      })
      : Promise.resolve({ data: rpcData, error: rpcError }));
    const maybeSingle = vi.fn().mockResolvedValue({
      data: placement,
      error: placementError,
    });
    const placementIdEq = vi.fn(() => ({ maybeSingle }));
    const organizationEq = vi.fn(() => ({ eq: placementIdEq }));
    const select = vi.fn(() => ({ eq: organizationEq }));
    const from = vi.fn(() => ({ select }));

    mocks.context.mockResolvedValue({
      supabase: { from, rpc },
      organizationId,
      membership: {
        id: "30000000-0000-4000-8000-000000000001",
        role: "owner",
      },
    });

    return { from, select, organizationEq, placementIdEq, rpc };
  }

  function expectSafeGenericConsumptionFailure(result: unknown) {
    expect(result).toEqual({
      ok: false,
      message: "The artwork version could not be recorded.",
      refreshRecommended: false,
    });
    const serialized = JSON.stringify(result);
    for (const forbidden of [
      "28000",
      "42501",
      "22023",
      "55000",
      "AUTH_REQUIRED",
      "NOT_AUTHORIZED",
      "ARTWORK_VERSION_STATE_CONFLICT",
      "authorized",
      "workflow",
      "secret",
      placementId,
      campaignId,
      ...validInput.intakeIds,
    ]) {
      expect(serialized).not.toContain(forbidden);
    }
  }

  it("derives organization and campaign server-side and sends only exact ordered RPC arguments", async () => {
    const { from, select, organizationEq, placementIdEq, rpc } =
      arrangeConsumption();

    const result = await consumeArtworkAssetIntakesIntoVersion(validInput);

    expect(from).not.toHaveBeenCalled();
    expect(select).not.toHaveBeenCalled();
    expect(organizationEq).not.toHaveBeenCalled();
    expect(placementIdEq).not.toHaveBeenCalled();
    expect(rpc).toHaveBeenCalledTimes(2);
    expect(rpc).toHaveBeenCalledWith("get_artwork_placement_context", {
      p_org_id: organizationId,
      p_placement_id: placementId,
    });
    expect(rpc).toHaveBeenCalledWith(
      "consume_artwork_asset_intakes_into_version",
      {
        p_org_id: organizationId,
        p_placement_id: placementId,
        p_intake_ids: [intakeId(2), intakeId(1)],
        p_submission_source: "advertiser_supplied",
        p_notes: "Final supplied artwork",
      },
    );
    const rpcPayload = JSON.stringify(rpc.mock.calls);
    expect(rpcPayload).not.toContain("p_assets");
    expect(rpcPayload).not.toContain("bucket");
    expect(rpcPayload).not.toContain("path");
    expect(rpcPayload).not.toContain("membership");
    expect(result).toEqual({
      ok: true,
      message: "Artwork version recorded.",
      replayed: false,
      refreshRecommended: false,
    });
    expect(JSON.stringify(result)).not.toContain("91000000");
    expect(JSON.stringify(result)).not.toContain(intakeId(1));
  });

  it("normalizes blank notes to null for exact replay compatibility", async () => {
    const { rpc } = arrangeConsumption();

    await consumeArtworkAssetIntakesIntoVersion({
      ...validInput,
      notes: "   ",
    });

    expect(rpc).toHaveBeenCalledWith(
      "consume_artwork_asset_intakes_into_version",
      expect.objectContaining({ p_notes: null }),
    );
  });

  it("maps an exact replay to the accepted safe success", async () => {
    arrangeConsumption({
      rpcData: [{
        version_id: "91000000-0000-4000-8000-000000000001",
        version_number: 1,
        consumed_intake_count: 2,
        artwork_status: "received",
        replayed: true,
      }],
    });

    await expect(
      consumeArtworkAssetIntakesIntoVersion(validInput),
    ).resolves.toEqual({
      ok: true,
      message: "Artwork version was already recorded.",
      replayed: true,
      refreshRecommended: false,
    });
  });

  it("revalidates only artwork and the trusted placement campaign on success", async () => {
    arrangeConsumption();

    await consumeArtworkAssetIntakesIntoVersion(validInput);

    expect(mocks.revalidatePath.mock.calls).toEqual([
      ["/artwork"],
      [`/campaigns/${campaignId}`],
    ]);
  });

  it.each([
    ["duplicate IDs", { intakeIds: [intakeId(1), intakeId(1)] }, "intakeIds"],
    ["no IDs", { intakeIds: [] }, "intakeIds"],
    ["too many IDs", { intakeIds: Array.from({ length: 51 }, (_, index) => intakeId(index + 1)) }, "intakeIds"],
    ["invalid source", { submissionSource: "email" }, "submissionSource"],
    ["overlong notes", { notes: "x".repeat(2001) }, "notes"],
  ])("rejects %s before trusted context", async (_label, override, field) => {
    const result = await consumeArtworkAssetIntakesIntoVersion({
      ...validInput,
      ...override,
    });

    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.fieldErrors?.[field]).toBeTruthy();
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects browser organization, auth, asset, and Storage fields without reflecting their names", async () => {
    const result = await consumeArtworkAssetIntakesIntoVersion({
      ...validInput,
      organizationId: "attacker",
      membershipId: "attacker",
      assets: [{ storage_bucket: "secret", storage_object_path: "secret" }],
    } as typeof validInput);

    expect(result.ok).toBe(false);
    expect(mocks.context).not.toHaveBeenCalled();
    expect(JSON.stringify(result)).not.toContain("organizationId");
    expect(JSON.stringify(result)).not.toContain("membershipId");
    expect(JSON.stringify(result)).not.toContain("storage");
    expect(JSON.stringify(result)).not.toContain("secret");
  });

  it("fails safely when the placement is outside the active organization", async () => {
    const { rpc } = arrangeConsumption({ placement: null });

    await expect(
      consumeArtworkAssetIntakesIntoVersion(validInput),
    ).resolves.toEqual({
      ok: false,
      message: "This artwork placement is no longer available.",
      refreshRecommended: true,
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["28000", "AUTH_REQUIRED", "no longer authorized"],
    ["42501", "NOT_AUTHORIZED", "no longer authorized"],
    ["22023", "PLACEMENT_NOT_FOUND", "no longer available"],
    ["55000", "PLACEMENT_CANCELED", "canceled placement"],
    ["55000", "ARTWORK_VERSION_STATE_CONFLICT", "workflow changed"],
    ["22023", "ARTWORK_INTAKE_INVALID", "current artwork requirements"],
    ["22023", "ARTWORK_INTAKE_NOT_FOUND", "selected uploads are no longer available"],
    ["55000", "ARTWORK_INTAKE_STATE_CONFLICT", "no longer uploaded"],
    ["55000", "ARTWORK_UPLOAD_NOT_FOUND", "could not be verified"],
    ["55000", "ARTWORK_UPLOAD_METADATA_MISMATCH", "finalized metadata"],
  ])("maps exact database token %s/%s safely and recommends refresh", async (code, databaseMessage, safeText) => {
    arrangeConsumption({
      rpcError: {
        code,
        message: databaseMessage,
        details: "internal details secret",
        hint: "internal hint secret",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await consumeArtworkAssetIntakesIntoVersion(validInput);

    expect(result.ok).toBe(false);
    expect(result.message).toContain(safeText);
    expect(result.refreshRecommended).toBe(true);
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("accepts only deliberate leading and trailing message whitespace", async () => {
    arrangeConsumption({
      rpcError: {
        code: "55000",
        message: " \tARTWORK_VERSION_STATE_CONFLICT\r\n",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    await expect(
      consumeArtworkAssetIntakesIntoVersion(validInput),
    ).resolves.toEqual({
      ok: false,
      message:
        "The artwork workflow changed. Refresh the workspace and try again.",
      refreshRecommended: true,
    });
    consoleError.mockRestore();
  });

  it.each([
    ["28000", "AUTH_REQUIRED secret"],
    ["28000", "prefix AUTH_REQUIRED"],
    ["28000", "AUTH_REQUIRED suffix"],
    ["42501", "NOT_AUTHORIZED_BUT_DIFFERENT"],
    ["55000", "ARTWORK_VERSION_STATE_CONFLICT additional text"],
    ["28000", "auth_required"],
    ["28000", "AUTH_REQUIRED\nsecret"],
    ["55000", "AUTH_REQUIRED"],
    ["XX000", "ARTWORK_VERSION_STATE_CONFLICT"],
    ["55000", "UNKNOWN_CONSUMPTION_TOKEN"],
  ])("keeps near-miss database failure %s/%s generic", async (code, databaseMessage) => {
    arrangeConsumption({
      rpcError: {
        code,
        message: databaseMessage,
        details: "AUTH_REQUIRED",
        hint: "ARTWORK_VERSION_STATE_CONFLICT",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await consumeArtworkAssetIntakesIntoVersion(validInput);

    expect(result).toEqual({
      ok: false,
      message: "The artwork version could not be recorded.",
      refreshRecommended: false,
    });
    expect(JSON.stringify(result)).not.toContain(databaseMessage);
    expect(result.message).not.toContain("authorized");
    expect(result.message).not.toContain("workflow");
    consoleError.mockRestore();
  });

  it.each([
    [
      "numeric code",
      { code: 55000, message: "ARTWORK_VERSION_STATE_CONFLICT" },
    ],
    [
      "object code",
      {
        code: { value: "55000" },
        message: "ARTWORK_VERSION_STATE_CONFLICT",
      },
    ],
    [
      "null code",
      { code: null, message: "ARTWORK_VERSION_STATE_CONFLICT" },
    ],
    ["numeric message", { code: "55000", message: 55000 }],
    [
      "object message",
      {
        code: "55000",
        message: { token: "ARTWORK_VERSION_STATE_CONFLICT" },
      },
    ],
    ["null message", { code: "55000", message: null }],
  ])("keeps a returned RPC error with %s generic", async (_label, rpcError) => {
    arrangeConsumption({ rpcError });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const operation = consumeArtworkAssetIntakesIntoVersion(validInput);

    await expect(operation).resolves.toBeDefined();
    expectSafeGenericConsumptionFailure(await operation);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    [
      "details",
      {
        code: "28000",
        message: "UNKNOWN_CONSUMPTION_TOKEN",
        details: "AUTH_REQUIRED",
      },
    ],
    [
      "hint",
      {
        code: "55000",
        message: "UNKNOWN_CONSUMPTION_TOKEN",
        hint: "ARTWORK_VERSION_STATE_CONFLICT",
      },
    ],
    [
      "an arbitrary nested property",
      {
        code: "42501",
        message: "UNKNOWN_CONSUMPTION_TOKEN",
        metadata: { nested: { token: "NOT_AUTHORIZED" } },
      },
    ],
  ])("does not trust an exact token found only in %s", async (_label, rpcError) => {
    arrangeConsumption({ rpcError });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const operation = consumeArtworkAssetIntakesIntoVersion(validInput);

    await expect(operation).resolves.toBeDefined();
    expectSafeGenericConsumptionFailure(await operation);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    [
      "a native Error",
      new Error(`raw RPC secret ${placementId} ARTWORK_VERSION_STATE_CONFLICT`),
    ],
    ["a partial PostgREST-shaped object", { code: "55000" }],
    ["an empty object", {}],
  ])("contains returned unexpected RPC error shape %s", async (_label, rpcError) => {
    arrangeConsumption({ rpcError });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const operation = consumeArtworkAssetIntakesIntoVersion(validInput);

    await expect(operation).resolves.toBeDefined();
    expectSafeGenericConsumptionFailure(await operation);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    [
      "a null rejection from the mocked RPC boundary",
      null,
    ],
    [
      "an unexpected rejected RPC dependency promise",
      new Error(`raw rejected RPC secret ${campaignId} 55000`),
    ],
  ])("contains %s", async (_label, rejection) => {
    const { rpc } = arrangeConsumption();
    rpc.mockRejectedValueOnce(rejection);
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const operation = consumeArtworkAssetIntakesIntoVersion(validInput);

    await expect(operation).resolves.toBeDefined();
    expectSafeGenericConsumptionFailure(await operation);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("contains a synchronously thrown RPC dependency exception", async () => {
    const { rpc } = arrangeConsumption();
    rpc.mockImplementationOnce(() => {
      throw new Error(`raw thrown RPC secret ${intakeId(1)} 42501`);
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const operation = consumeArtworkAssetIntakesIntoVersion(validInput);

    await expect(operation).resolves.toBeDefined();
    expectSafeGenericConsumptionFailure(await operation);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("contains a rejected trusted-context dependency promise", async () => {
    mocks.context.mockRejectedValueOnce(
      new Error(`raw context secret ${organizationId} AUTH_REQUIRED`),
    );
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const operation = consumeArtworkAssetIntakesIntoVersion(validInput);

    await expect(operation).resolves.toBeDefined();
    expectSafeGenericConsumptionFailure(await operation);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("maps unknown database and malformed success results generically", async () => {
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);
    arrangeConsumption({
      rpcError: {
        code: "XX000",
        message: "function table bucket path internal UUID secret",
      },
    });

    const databaseFailure =
      await consumeArtworkAssetIntakesIntoVersion(validInput);
    expect(databaseFailure).toEqual({
      ok: false,
      message: "The artwork version could not be recorded.",
      refreshRecommended: false,
    });
    expect(JSON.stringify(databaseFailure)).not.toContain("secret");

    vi.clearAllMocks();
    arrangeConsumption({
      rpcData: [{
        version_id: "91000000-0000-4000-8000-000000000001",
        version_number: 1,
        consumed_intake_count: 1,
        artwork_status: "received",
        replayed: false,
      }],
    });
    const malformed = await consumeArtworkAssetIntakesIntoVersion(validInput);
    expect(malformed).toEqual({
      ok: false,
      message: "The artwork version could not be recorded.",
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });
});

describe("reviewCurrentArtworkVersion", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const membershipId = "30000000-0000-4000-8000-000000000001";
  const placementId = "80000000-0000-4000-8000-000000000001";
  const versionId = "91000000-0000-4000-8000-000000000001";
  const decisionId = "92000000-0000-4000-8000-000000000001";
  const validRevisionInput = {
    placementId,
    expectedVersionId: versionId,
    decision: "request_revision" as const,
    notes: "  Please replace the low-resolution logo.  ",
  };

  beforeEach(() => {
    vi.clearAllMocks();
  });

  function arrangeReview({
    rpcData = [{
      review_decision_id: decisionId,
      artwork_version_id: versionId,
      decision: "request_revision",
      artwork_status: "revision_required",
      replayed: false,
    }],
    rpcError = null,
  }: {
    rpcData?: unknown;
    rpcError?: unknown;
  } = {}) {
    const rpc = vi.fn().mockResolvedValue({
      data: rpcData,
      error: rpcError,
    });
    const mutations = {
      insert: vi.fn(),
      update: vi.fn(),
      upsert: vi.fn(),
      delete: vi.fn(),
    };
    const from = vi.fn(() => mutations);

    mocks.context.mockResolvedValue({
      supabase: { rpc, from },
      user: { id: "10000000-0000-4000-8000-000000000001" },
      organizationId,
      membership: {
        id: membershipId,
        organization_id: organizationId,
        role: "owner",
      },
    });

    return { rpc, from, mutations };
  }

  it("derives trusted context and sends the exact revision RPC argument object", async () => {
    const { rpc, from, mutations } = arrangeReview();

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(mocks.context).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("review_current_artwork_version", {
      p_org_id: organizationId,
      p_placement_id: placementId,
      p_expected_version_id: versionId,
      p_decision: "request_revision",
      p_notes: "  Please replace the low-resolution logo.  ",
    });
    expect(from).not.toHaveBeenCalled();
    expect(mutations.insert).not.toHaveBeenCalled();
    expect(mutations.update).not.toHaveBeenCalled();
    expect(mutations.upsert).not.toHaveBeenCalled();
    expect(mutations.delete).not.toHaveBeenCalled();
    expect(rpc.mock.calls.map(([name]) => name)).not.toContain(
      "transition_artwork_status",
    );
    expect(result).toEqual({
      ok: true,
      message: "Artwork revision was requested.",
      decision: "request_revision",
      artworkStatus: "revision_required",
      replayed: false,
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it("accepts exactly 2,000 normalized Unicode code points without rewriting raw notes", async () => {
    const normalizedNotes = `${"😀\n".repeat(999)}😀a`;
    const notes = `\uFEFF ${normalizedNotes}\u3000`;
    const { rpc } = arrangeReview();

    const result = await reviewCurrentArtworkVersion({
      ...validRevisionInput,
      notes,
    });

    expect(Array.from(normalizedNotes)).toHaveLength(2_000);
    expect(Array.from(notes)).toHaveLength(2_003);
    expect(rpc).toHaveBeenCalledWith("review_current_artwork_version", {
      p_org_id: organizationId,
      p_placement_id: placementId,
      p_expected_version_id: versionId,
      p_decision: "request_revision",
      p_notes: notes,
    });
    expect(result.ok).toBe(true);
  });

  it("accepts approval with null notes and returns only the safe result", async () => {
    const { rpc } = arrangeReview({
      rpcData: [{
        review_decision_id: decisionId,
        artwork_version_id: versionId,
        decision: "approve",
        artwork_status: "approved",
        replayed: false,
      }],
    });

    const result = await reviewCurrentArtworkVersion({
      placementId,
      expectedVersionId: versionId,
      decision: "approve",
      notes: null,
    });

    expect(rpc).toHaveBeenCalledWith("review_current_artwork_version", {
      p_org_id: organizationId,
      p_placement_id: placementId,
      p_expected_version_id: versionId,
      p_decision: "approve",
      p_notes: null,
    });
    expect(result).toEqual({
      ok: true,
      message: "Artwork was approved.",
      decision: "approve",
      artworkStatus: "approved",
      replayed: false,
      refreshRecommended: true,
    });
    const serialized = JSON.stringify(result);
    for (const forbidden of [
      decisionId,
      versionId,
      organizationId,
      membershipId,
      "reviewer",
      "package",
      "storage",
      "audit",
      "secret",
    ]) {
      expect(serialized).not.toContain(forbidden);
    }
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it("preserves committed review success when path revalidation throws", async () => {
    arrangeReview();
    mocks.revalidatePath.mockImplementationOnce(() => {
      throw new Error("unexpected revalidation failure");
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: true,
      message: "Artwork revision was requested.",
      decision: "request_revision",
      artworkStatus: "revision_required",
      replayed: false,
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
    expect(consoleError).toHaveBeenCalledWith(
      "Artwork review revalidation failed",
    );
    consoleError.mockRestore();
  });

  it.each([
    [
      "revision request",
      {
        decision: "request_revision" as const,
        notes: "Please revise the logo.",
      },
      {
        decision: "request_revision",
        artwork_status: "revision_required",
      },
      "This artwork revision request was already recorded.",
    ],
    [
      "approval",
      {
        decision: "approve" as const,
        notes: null,
      },
      {
        decision: "approve",
        artwork_status: "approved",
      },
      "This artwork approval was already recorded.",
    ],
  ])("treats an exact %s replay as success without a second RPC", async (
    _label,
    input,
    row,
    message,
  ) => {
    const { rpc } = arrangeReview({
      rpcData: [{
        review_decision_id: decisionId,
        artwork_version_id: versionId,
        ...row,
        replayed: true,
      }],
    });

    const result = await reviewCurrentArtworkVersion({
      placementId,
      expectedVersionId: versionId,
      ...input,
    });

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(result).toEqual({
      ok: true,
      message,
      decision: input.decision,
      artworkStatus: row.artwork_status,
      replayed: true,
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it.each([
    ["missing placement ID", { placementId: undefined }],
    ["malformed placement ID", { placementId: "not-a-uuid" }],
    ["missing expected version", { expectedVersionId: undefined }],
    ["malformed expected version", { expectedVersionId: "not-a-uuid" }],
    ["invalid decision", { decision: "revision_required" }],
    ["case-variant decision", { decision: "Approve" }],
    ["whitespace-padded decision", { decision: " approve " }],
    ["missing notes", { notes: undefined }],
    ["notes of the wrong type", { notes: 123 }],
    ["2,001 normalized code points", { notes: `\uFEFF${"😀".repeat(2_001)}\u3000` }],
  ])("rejects %s before loading trusted context", async (_label, override) => {
    const input: Record<string, unknown> = {
      ...validRevisionInput,
      ...override,
    };
    for (const [key, value] of Object.entries(override)) {
      if (value === undefined) delete input[key];
    }

    const result = await reviewCurrentArtworkVersion(
      input as Parameters<typeof reviewCurrentArtworkVersion>[0],
    );

    expect(result).toEqual({
      ok: false,
      message: "Review the artwork review details.",
      refreshRecommended: false,
    });
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["organizationId", "attacker-organization"],
    ["membershipId", "attacker-membership"],
    ["role", "owner"],
    ["reviewerId", "attacker-reviewer"],
    ["artworkStatus", "approved"],
    ["packageId", "attacker-package"],
    ["status", "received"],
    ["replayed", "true"],
    ["storageMetadata", "attacker-storage-metadata"],
    ["arbitraryUnknownKey", "attacker-arbitrary-value"],
  ])("rejects the unknown browser field %s", async (key, value) => {
    const result = await reviewCurrentArtworkVersion({
      ...validRevisionInput,
      [key]: value,
    } as Parameters<typeof reviewCurrentArtworkVersion>[0]);

    expect(result).toEqual({
      ok: false,
      message: "Review the artwork review details.",
      refreshRecommended: false,
    });
    expect(mocks.context).not.toHaveBeenCalled();
    expect(JSON.stringify(result)).not.toContain(value);
  });

  it.each([
    [
      "28000",
      "AUTH_REQUIRED",
      "You are no longer authorized to review this artwork.",
      true,
    ],
    [
      "42501",
      "NOT_AUTHORIZED",
      "You are no longer authorized to review this artwork.",
      true,
    ],
    [
      "22023",
      "PLACEMENT_NOT_FOUND",
      "The artwork is no longer available for review.",
      true,
    ],
    [
      "55000",
      "PLACEMENT_CANCELED",
      "The artwork is no longer available for review.",
      true,
    ],
    [
      "22023",
      "ARTWORK_REVIEW_INVALID",
      "Revision notes are required and must be 2,000 characters or fewer.",
      false,
    ],
    [
      "55000",
      "ARTWORK_ASSET_STATE_CONFLICT",
      "The current artwork files could not be verified for approval.",
      true,
    ],
    [
      "55000",
      "ARTWORK_UPLOAD_NOT_FOUND",
      "One or more artwork files are missing.",
      true,
    ],
    [
      "55000",
      "ARTWORK_UPLOAD_METADATA_MISMATCH",
      "One or more artwork files no longer match their recorded metadata.",
      true,
    ],
    [
      "55000",
      "ARTWORK_REVIEW_REQUIRED",
      "The artwork review could not be completed.",
      true,
    ],
  ])("maps only the exact database pair %s/%s", async (
    code,
    databaseMessage,
    safeMessage,
    refreshRecommended,
  ) => {
    arrangeReview({
      rpcError: {
        code,
        message: databaseMessage,
        details: "internal SQL details secret",
        hint: "internal SQL hint secret",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: false,
      message: safeMessage,
      refreshRecommended,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    [
      "historical expected version, existing decision, or non-received status",
      "ARTWORK_REVIEW_STATE_CONFLICT",
      "This artwork review is no longer current because the version, decision, or status has changed. Refresh the page and review the latest artwork state.",
    ],
    [
      "null or invalid authoritative current-version pointer",
      "ARTWORK_VERSION_STATE_CONFLICT",
      "This artwork version is no longer current. Refresh the page and review the latest version.",
    ],
  ])("maps migration 014's %s condition from %s", async (
    _databaseCondition,
    databaseMessage,
    safeMessage,
  ) => {
    arrangeReview({
      rpcError: {
        code: "55000",
        message: databaseMessage,
        details: "internal SQL details secret",
        hint: "internal SQL hint secret",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: false,
      message: safeMessage,
      refreshRecommended: true,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    ["leading whitespace", "55000", " ARTWORK_REVIEW_STATE_CONFLICT"],
    ["trailing whitespace", "55000", "ARTWORK_REVIEW_STATE_CONFLICT "],
    ["newline before token", "55000", "\nARTWORK_REVIEW_STATE_CONFLICT"],
    ["newline after token", "55000", "ARTWORK_REVIEW_STATE_CONFLICT\n"],
    ["case variation", "55000", "artwork_review_state_conflict"],
    ["correct token with wrong SQLSTATE", "22023", "ARTWORK_REVIEW_STATE_CONFLICT"],
    ["correct SQLSTATE with unknown token", "55000", "UNKNOWN_REVIEW_TOKEN"],
    ["token only in details", "55000", "UNKNOWN_REVIEW_TOKEN"],
    ["token only in hint", "55000", "UNKNOWN_REVIEW_TOKEN"],
  ])("keeps the %s near miss generic", async (
    label,
    code,
    databaseMessage,
  ) => {
    arrangeReview({
      rpcError: {
        code,
        message: databaseMessage,
        details:
          label === "token only in details"
            ? "ARTWORK_REVIEW_STATE_CONFLICT"
            : "secret details",
        hint:
          label === "token only in hint"
            ? "ARTWORK_REVIEW_STATE_CONFLICT"
            : "secret hint",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: false,
      message: "The artwork review could not be completed.",
      refreshRecommended: false,
    });
    expect(JSON.stringify(result)).not.toContain(databaseMessage);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("keeps non-string top-level error messages generic", async () => {
    arrangeReview({
      rpcError: {
        code: "55000",
        message: { token: "ARTWORK_REVIEW_STATE_CONFLICT" },
        details: "secret details",
        hint: "secret hint",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: false,
      message: "The artwork review could not be completed.",
      refreshRecommended: false,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("keeps inherited and accessor error fields generic without invoking accessors", async () => {
    const accessorCode = vi.fn(() => "55000");
    const accessorMessage = vi.fn(() => "ARTWORK_REVIEW_STATE_CONFLICT");
    const accessorError = {};
    Object.defineProperties(accessorError, {
      code: { enumerable: true, get: accessorCode },
      message: { enumerable: true, get: accessorMessage },
    });
    const inheritedError = Object.create({
      code: "55000",
      message: "ARTWORK_REVIEW_STATE_CONFLICT",
    }) as Record<string, unknown>;
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    for (const rpcError of [inheritedError, accessorError]) {
      vi.clearAllMocks();
      arrangeReview({ rpcError });

      const result = await reviewCurrentArtworkVersion(validRevisionInput);

      expect(result).toEqual({
        ok: false,
        message: "The artwork review could not be completed.",
        refreshRecommended: false,
      });
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
    expect(accessorCode).not.toHaveBeenCalled();
    expect(accessorMessage).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("rejects contradictory rows, malformed replay values, and missing result fields", async () => {
    const baseRow = {
      review_decision_id: decisionId,
      artwork_version_id: versionId,
      decision: "request_revision",
      artwork_status: "revision_required",
      replayed: false,
    };
    const malformedRows = [
      { ...baseRow, decision: "approve", artwork_status: "revision_required" },
      { ...baseRow, replayed: "false" },
      { ...baseRow, review_decision_id: "not-a-uuid" },
      { ...baseRow, unexpected_database_field: "secret" },
      {
        review_decision_id: decisionId,
        artwork_version_id: versionId,
        decision: "request_revision",
        replayed: false,
      },
    ];

    for (const row of malformedRows) {
      vi.clearAllMocks();
      arrangeReview({ rpcData: [row] });

      const result = await reviewCurrentArtworkVersion(validRevisionInput);

      expect(result).toEqual({
        ok: false,
        message: "The artwork review could not be completed.",
        refreshRecommended: true,
      });
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
  });

  it("requires exactly one RPC result row and rejects non-array result objects", async () => {
    const validRow = {
      review_decision_id: decisionId,
      artwork_version_id: versionId,
      decision: "request_revision",
      artwork_status: "revision_required",
      replayed: false,
    };

    for (const rpcData of [[], [validRow, validRow], validRow]) {
      vi.clearAllMocks();
      arrangeReview({ rpcData });

      const result = await reviewCurrentArtworkVersion(validRevisionInput);

      expect(result).toEqual({
        ok: false,
        message: "The artwork review could not be completed.",
        refreshRecommended: true,
      });
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
  });

  it("contains malformed RPC success data without exposing it", async () => {
    arrangeReview({
      rpcData: [{
        review_decision_id: decisionId,
        artwork_version_id: "93000000-0000-4000-8000-000000000001",
        decision: "approve",
        artwork_status: "approved",
        replayed: false,
        raw_database_error: "secret SQL",
      }],
    });

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: false,
      message: "The artwork review could not be completed.",
      refreshRecommended: true,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("contains an unexpected trusted-context failure", async () => {
    mocks.context.mockRejectedValueOnce(
      new Error("secret organization membership profile failure"),
    );
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await reviewCurrentArtworkVersion(validRevisionInput);

    expect(result).toEqual({
      ok: false,
      message: "The artwork review could not be completed.",
      refreshRecommended: false,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });
});

describe("releaseCurrentArtworkVersionForPrint", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const membershipId = "30000000-0000-4000-8000-000000000001";
  const placementId = "80000000-0000-4000-8000-000000000001";
  const versionId = "91000000-0000-4000-8000-000000000001";
  const releaseId = "92000000-0000-4000-8000-000000000001";
  const validInput = { placementId, expectedVersionId: versionId };
  const validRow = {
    print_ready_release_id: releaseId,
    artwork_version_id: versionId,
    artwork_status: "print_ready",
    replayed: false,
  };
  const genericFailure = {
    ok: false,
    message: "The artwork could not be released as print ready.",
    refreshRecommended: false,
  };

  beforeEach(() => {
    vi.clearAllMocks();
  });

  function arrangeRelease({
    rpcData = [validRow],
    rpcError = null,
  }: {
    rpcData?: unknown;
    rpcError?: unknown;
  } = {}) {
    const rpc = vi.fn().mockResolvedValue({
      data: rpcData,
      error: rpcError,
    });
    const mutations = {
      insert: vi.fn(),
      update: vi.fn(),
      upsert: vi.fn(),
      delete: vi.fn(),
    };
    const from = vi.fn(() => mutations);

    mocks.context.mockResolvedValue({
      supabase: { rpc, from },
      user: { id: "10000000-0000-4000-8000-000000000001" },
      profile: { id: "10000000-0000-4000-8000-000000000001" },
      organizationId,
      membership: {
        id: membershipId,
        organization_id: organizationId,
        role: "salesperson",
      },
    });

    return { rpc, from, mutations };
  }

  it("derives trusted context and calls only the dedicated RPC once with exact arguments", async () => {
    const { rpc, from, mutations } = arrangeRelease();

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(mocks.context).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(
      "release_current_artwork_version_for_print",
      {
        p_org_id: organizationId,
        p_placement_id: placementId,
        p_expected_version_id: versionId,
      },
    );
    expect(rpc.mock.calls.map(([name]) => name)).not.toContain(
      "transition_artwork_status",
    );
    expect(from).not.toHaveBeenCalled();
    expect(mutations.insert).not.toHaveBeenCalled();
    expect(mutations.update).not.toHaveBeenCalled();
    expect(mutations.upsert).not.toHaveBeenCalled();
    expect(mutations.delete).not.toHaveBeenCalled();
    expect(result).toEqual({
      ok: true,
      message: "Artwork was released as print ready.",
      artworkStatus: "print_ready",
      replayed: false,
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it("treats exact replay as success without a second RPC or leaking release data", async () => {
    const { rpc } = arrangeRelease({
      rpcData: [{ ...validRow, replayed: true }],
    });

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(result).toEqual({
      ok: true,
      message: "This artwork was already released as print ready.",
      artworkStatus: "print_ready",
      replayed: true,
      refreshRecommended: true,
    });
    expect(JSON.stringify(result)).not.toContain(releaseId);
    expect(JSON.stringify(result)).not.toContain(versionId);
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it.each([
    ["missing placement", { placementId: undefined }],
    ["malformed placement", { placementId: "not-a-uuid" }],
    ["null placement", { placementId: null }],
    ["array placement", { placementId: [placementId] }],
    ["missing expected version", { expectedVersionId: undefined }],
    ["malformed expected version", { expectedVersionId: "not-a-uuid" }],
    ["null expected version", { expectedVersionId: null }],
    ["array expected version", { expectedVersionId: [versionId] }],
  ])("rejects %s before trusted-context lookup", async (_label, override) => {
    const input: Record<string, unknown> = { ...validInput, ...override };
    for (const [key, value] of Object.entries(override)) {
      if (value === undefined) delete input[key];
    }

    const result = await releaseCurrentArtworkVersionForPrint(
      input as Parameters<typeof releaseCurrentArtworkVersionForPrint>[0],
    );

    expect(result).toEqual({
      ok: false,
      message: "Review the print-ready release details.",
      refreshRecommended: false,
    });
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["organizationId", "attacker-organization"],
    ["organization", "attacker-organization"],
    ["membershipId", "attacker-membership"],
    ["membership", "attacker-membership"],
    ["role", "owner"],
    ["packageId", "attacker-package"],
    ["package", "attacker-package"],
    ["approvalDecisionId", "attacker-approval"],
    ["reviewDecision", "attacker-review"],
    ["printReadyReleaseId", "attacker-release"],
    ["releaseId", "attacker-release"],
    ["releaser", "attacker-releaser"],
    ["replayed", true],
    ["artworkStatus", "approved"],
    ["status", "approved"],
    ["asset", "attacker-asset"],
    ["storageBucket", "attacker-bucket"],
    ["bucket", "attacker-bucket"],
    ["storageObjectPath", "attacker-path"],
    ["path", "attacker-path"],
    ["storageMetadata", { size: 1 }],
  ])("rejects the unknown browser field %s", async (key, value) => {
    const result = await releaseCurrentArtworkVersionForPrint({
      ...validInput,
      [key]: value,
    } as Parameters<typeof releaseCurrentArtworkVersionForPrint>[0]);

    expect(result).toEqual({
      ok: false,
      message: "Review the print-ready release details.",
      refreshRecommended: false,
    });
    expect(mocks.context).not.toHaveBeenCalled();
    expect(JSON.stringify(result)).not.toContain(String(value));
  });

  it.each([
    ["null input", null],
    ["array input", [validInput]],
  ])("rejects %s before trusted-context lookup", async (_label, input) => {
    const result = await releaseCurrentArtworkVersionForPrint(
      input as unknown as Parameters<
        typeof releaseCurrentArtworkVersionForPrint
      >[0],
    );

    expect(result).toEqual({
      ok: false,
      message: "Review the print-ready release details.",
      refreshRecommended: false,
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    [
      "28000",
      "AUTH_REQUIRED",
      "You are no longer authorized to release this artwork for printing.",
      true,
    ],
    [
      "42501",
      "NOT_AUTHORIZED",
      "You are no longer authorized to release this artwork for printing.",
      true,
    ],
    [
      "22023",
      "PLACEMENT_NOT_FOUND",
      "The artwork is no longer available for print-ready release.",
      true,
    ],
    [
      "55000",
      "PLACEMENT_CANCELED",
      "The artwork is no longer available for print-ready release.",
      true,
    ],
    [
      "22023",
      "ARTWORK_PRINT_READY_INVALID",
      "Review the print-ready release details.",
      false,
    ],
    [
      "55000",
      "ARTWORK_PRINT_READY_STATE_CONFLICT",
      "The print-ready release state has changed or could not be verified. Refresh the page and review the current artwork.",
      true,
    ],
    [
      "55000",
      "ARTWORK_VERSION_STATE_CONFLICT",
      "The current artwork version could not be verified. Refresh the page and review the latest version.",
      true,
    ],
    [
      "55000",
      "ARTWORK_REVIEW_STATE_CONFLICT",
      "The required artwork approval could not be verified.",
      true,
    ],
    [
      "55000",
      "ARTWORK_ASSET_STATE_CONFLICT",
      "The current artwork files could not be verified for printing.",
      true,
    ],
    [
      "55000",
      "ARTWORK_UPLOAD_NOT_FOUND",
      "One or more artwork files are missing.",
      true,
    ],
    [
      "55000",
      "ARTWORK_UPLOAD_METADATA_MISMATCH",
      "One or more artwork files no longer match their recorded metadata.",
      true,
    ],
    [
      "55000",
      "ARTWORK_PRINT_READY_RELEASE_REQUIRED",
      "The artwork could not be released as print ready.",
      false,
    ],
    [
      "55000",
      "ARTWORK_PRINT_READY_RELEASE_IMMUTABLE",
      "The artwork could not be released as print ready.",
      false,
    ],
  ])("maps only the exact database pair %s/%s", async (
    code,
    databaseMessage,
    safeMessage,
    refreshRecommended,
  ) => {
    arrangeRelease({
      rpcError: {
        code,
        message: databaseMessage,
        details: "secret SQL details",
        hint: "secret SQL hint",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(result).toEqual({
      ok: false,
      message: safeMessage,
      refreshRecommended,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    [
      "leading whitespace",
      { code: "55000", message: " ARTWORK_PRINT_READY_STATE_CONFLICT" },
    ],
    [
      "trailing whitespace",
      { code: "55000", message: "ARTWORK_PRINT_READY_STATE_CONFLICT " },
    ],
    [
      "newline before",
      { code: "55000", message: "\nARTWORK_PRINT_READY_STATE_CONFLICT" },
    ],
    [
      "newline after",
      { code: "55000", message: "ARTWORK_PRINT_READY_STATE_CONFLICT\n" },
    ],
    [
      "tab",
      { code: "55000", message: "ARTWORK_PRINT_READY_STATE_CONFLICT\t" },
    ],
    [
      "case variation",
      { code: "55000", message: "artwork_print_ready_state_conflict" },
    ],
    [
      "correct token with wrong SQLSTATE",
      { code: "22023", message: "ARTWORK_PRINT_READY_STATE_CONFLICT" },
    ],
    [
      "correct SQLSTATE with unknown token",
      { code: "55000", message: "UNKNOWN_RELEASE_TOKEN" },
    ],
    [
      "token only in details",
      {
        code: "55000",
        message: "UNKNOWN_RELEASE_TOKEN",
        details: "ARTWORK_PRINT_READY_STATE_CONFLICT",
      },
    ],
    [
      "token only in hint",
      {
        code: "55000",
        message: "UNKNOWN_RELEASE_TOKEN",
        hint: "ARTWORK_PRINT_READY_STATE_CONFLICT",
      },
    ],
    [
      "non-string message",
      {
        code: "55000",
        message: { token: "ARTWORK_PRINT_READY_STATE_CONFLICT" },
      },
    ],
    [
      "non-string SQLSTATE",
      { code: 55000, message: "ARTWORK_PRINT_READY_STATE_CONFLICT" },
    ],
    [
      "number message",
      { code: "55000", message: 55000 },
    ],
    [
      "null message",
      { code: "55000", message: null },
    ],
  ])("keeps the %s near miss generic", async (_label, rpcError) => {
    arrangeRelease({ rpcError });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(result).toEqual(genericFailure);
    expect(JSON.stringify(result)).not.toContain(
      "ARTWORK_PRINT_READY_STATE_CONFLICT",
    );
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("keeps inherited and accessor error fields generic without invoking accessors", async () => {
    const accessorCode = vi.fn(() => "55000");
    const accessorMessage = vi.fn(() => "ARTWORK_PRINT_READY_STATE_CONFLICT");
    const accessorError = {};
    Object.defineProperties(accessorError, {
      code: { enumerable: true, get: accessorCode },
      message: { enumerable: true, get: accessorMessage },
    });
    const inheritedError = Object.create({
      code: "55000",
      message: "ARTWORK_PRINT_READY_STATE_CONFLICT",
    }) as Record<string, unknown>;
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    for (const rpcError of [inheritedError, accessorError]) {
      vi.clearAllMocks();
      arrangeRelease({ rpcError });

      const result = await releaseCurrentArtworkVersionForPrint(validInput);

      expect(result).toEqual(genericFailure);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
    expect(accessorCode).not.toHaveBeenCalled();
    expect(accessorMessage).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("rejects every missing RPC result field without revalidation", async () => {
    for (const field of Object.keys(validRow)) {
      vi.clearAllMocks();
      const row: Record<string, unknown> = { ...validRow };
      delete row[field];
      arrangeRelease({ rpcData: [row] });

      const result = await releaseCurrentArtworkVersionForPrint(validInput);

      expect(result).toEqual(genericFailure);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
  });

  it("requires exactly one plain own-property RPC result row", async () => {
    const inheritedRow = Object.assign(
      Object.create({ inherited: "secret" }) as Record<string, unknown>,
      validRow,
    );
    const accessorRead = vi.fn(() => releaseId);
    const accessorRow = { ...validRow } as Record<string, unknown>;
    Object.defineProperty(accessorRow, "print_ready_release_id", {
      enumerable: true,
      get: accessorRead,
    });
    const nonEnumerableRow = { ...validRow };
    Object.defineProperty(nonEnumerableRow, "print_ready_release_id", {
      enumerable: false,
      value: releaseId,
    });

    for (const rpcData of [
      [],
      [validRow, validRow],
      null,
      [null],
      [[...Object.values(validRow)]],
      [inheritedRow],
      [accessorRow],
      [nonEnumerableRow],
      [{ ...validRow, unexpected_field: "contradiction" }],
    ]) {
      vi.clearAllMocks();
      arrangeRelease({ rpcData });

      const result = await releaseCurrentArtworkVersionForPrint(validInput);

      expect(result).toEqual(genericFailure);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
    expect(accessorRead).not.toHaveBeenCalled();
  });

  it("accepts a deliberate null-prototype RPC result row", async () => {
    const nullPrototypeRow = Object.assign(
      Object.create(null) as Record<string, unknown>,
      validRow,
    );
    arrangeRelease({ rpcData: [nullPrototypeRow] });

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(result).toEqual({
      ok: true,
      message: "Artwork was released as print ready.",
      artworkStatus: "print_ready",
      replayed: false,
      refreshRecommended: true,
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
  });

  it.each([
    ["malformed release ID", { print_ready_release_id: "not-a-uuid" }],
    ["malformed version ID", { artwork_version_id: "not-a-uuid" }],
    [
      "wrong version ID",
      { artwork_version_id: "93000000-0000-4000-8000-000000000001" },
    ],
    ["wrong artwork status", { artwork_status: "approved" }],
    ["nonboolean replay", { replayed: "false" }],
  ])("rejects %s without revalidation", async (_label, override) => {
    arrangeRelease({ rpcData: [{ ...validRow, ...override }] });

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(result).toEqual(genericFailure);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("returns minimal success and failure shapes without database or context leakage", async () => {
    arrangeRelease();
    const success = await releaseCurrentArtworkVersionForPrint(validInput);

    vi.clearAllMocks();
    arrangeRelease({
      rpcError: {
        code: "55000",
        message: "UNKNOWN_RELEASE_TOKEN",
        details: "secret database approval package storage audit",
        hint: releaseId,
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);
    const failure = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(Object.keys(success).sort()).toEqual([
      "artworkStatus",
      "message",
      "ok",
      "refreshRecommended",
      "replayed",
    ]);
    expect(Object.keys(failure).sort()).toEqual([
      "message",
      "ok",
      "refreshRecommended",
    ]);
    const serialized = JSON.stringify({ success, failure });
    for (const forbidden of [
      releaseId,
      versionId,
      organizationId,
      membershipId,
      "approval",
      "package",
      "storage",
      "audit",
      "database",
      "55000",
      "UNKNOWN_RELEASE_TOKEN",
    ]) {
      expect(serialized).not.toContain(forbidden);
    }
    consoleError.mockRestore();
  });

  it("contains unexpected trusted-context failures without revalidation", async () => {
    mocks.context.mockRejectedValueOnce(
      new Error("secret organization membership profile failure"),
    );
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(result).toEqual(genericFailure);
    expect(JSON.stringify(result)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("preserves terminal success if artwork revalidation throws", async () => {
    const { rpc } = arrangeRelease();
    mocks.revalidatePath.mockImplementationOnce(() => {
      throw new Error("secret cache failure");
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCurrentArtworkVersionForPrint(validInput);

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"]]);
    expect(result).toEqual({
      ok: true,
      message: "Artwork was released as print ready.",
      artworkStatus: "print_ready",
      replayed: false,
      refreshRecommended: true,
    });
    expect(JSON.stringify(result)).not.toContain("secret");
    consoleError.mockRestore();
  });
});

describe("releaseCampaignToReadyForPrint", () => {
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const membershipId = "30000000-0000-4000-8000-000000000001";
  const campaignId = "50000000-0000-4000-8000-000000000001";
  const operationId = "60000000-0000-4000-8000-000000000001";
  const productionReleaseId = "70000000-0000-4000-8000-000000000001";
  const validInput = { campaignId, operationId };
  const validRow = {
    campaign_id: campaignId,
    previous_status: "proofing",
    current_status: "ready_for_print",
    production_release_id: productionReleaseId,
    released_at: "2026-08-07T12:34:56.789Z",
    replayed: false,
  };
  const validationFailure = {
    ok: false,
    message: "Review the campaign release details.",
    refreshRecommended: false,
  };
  const genericFailure = {
    ok: false,
    message: "Campaign release could not be completed safely.",
    refreshRecommended: false,
  };

  beforeEach(() => {
    vi.clearAllMocks();
  });

  function arrangeRelease({
    rpcData = [validRow],
    rpcError = null,
    role = "sales_manager",
  }: {
    rpcData?: unknown;
    rpcError?: unknown;
    role?: string;
  } = {}) {
    const rpc = vi.fn().mockResolvedValue({
      data: rpcData,
      error: rpcError,
    });
    const mutations = {
      insert: vi.fn(),
      update: vi.fn(),
      upsert: vi.fn(),
      delete: vi.fn(),
      select: vi.fn(),
    };
    const from = vi.fn(() => mutations);

    mocks.context.mockResolvedValue({
      supabase: { rpc, from },
      user: { id: "10000000-0000-4000-8000-000000000001" },
      profile: { id: "10000000-0000-4000-8000-000000000001" },
      organizationId,
      membership: {
        id: membershipId,
        organization_id: organizationId,
        role,
      },
    });

    return { rpc, from, mutations };
  }

  const invoke = (input: unknown) =>
    releaseCampaignToReadyForPrint(
      input as Parameters<typeof releaseCampaignToReadyForPrint>[0],
    );

  it("uses trusted organization context and calls only the dedicated release RPC with exact parameters", async () => {
    const { rpc, from, mutations } = arrangeRelease();

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(mocks.context).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith(
      "release_campaign_to_ready_for_print",
      {
        p_org_id: organizationId,
        p_campaign_id: campaignId,
        p_operation_id: operationId,
      },
    );
    expect(Object.keys(rpc.mock.calls[0][1]).sort()).toEqual([
      "p_campaign_id",
      "p_operation_id",
      "p_org_id",
    ]);
    expect(rpc.mock.calls.map(([name]) => name)).not.toContain(
      "transition_campaign_status",
    );
    expect(rpc.mock.calls.map(([name]) => name)).not.toContain(
      "calculate_campaign_production_readiness",
    );
    expect(from).not.toHaveBeenCalled();
    expect(mutations.insert).not.toHaveBeenCalled();
    expect(mutations.update).not.toHaveBeenCalled();
    expect(mutations.upsert).not.toHaveBeenCalled();
    expect(mutations.delete).not.toHaveBeenCalled();
    expect(mutations.select).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    expect(result).toEqual({
      ok: true,
      message: "Campaign released and is ready for print.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it("leaves the role decision to the database and preserves exact replay success", async () => {
    const { rpc } = arrangeRelease({
      rpcData: [{ ...validRow, replayed: true }],
      role: "finance",
    });

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(result).toEqual({
      ok: true,
      message: "Campaign was already released successfully.",
      replayed: true,
      refreshRecommended: true,
    });
    const serialized = JSON.stringify(result);
    expect(serialized).not.toContain(productionReleaseId);
    expect(serialized).not.toContain(operationId);
    expect(serialized).not.toContain(organizationId);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["null", null],
    ["undefined", undefined],
    ["string primitive", campaignId],
    ["number primitive", 1],
    ["boolean primitive", true],
    ["array", [validInput]],
    ["missing campaign", { operationId }],
    ["missing operation", { campaignId }],
    ["malformed campaign UUID", { ...validInput, campaignId: "not-a-uuid" }],
    ["noncanonical campaign UUID", { ...validInput, campaignId: "ABCDEFAB-0000-4000-8000-000000000001" }],
    ["malformed operation UUID", { ...validInput, operationId: "not-a-uuid" }],
    ["noncanonical operation UUID", { ...validInput, operationId: "ABCDEFAB-0000-4000-8000-000000000002" }],
  ])("rejects %s input before trusted-context lookup", async (_label, input) => {
    const result = await invoke(input);

    expect(result).toEqual(validationFailure);
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["organizationId", "attacker-organization"],
    ["organization", "attacker-organization"],
    ["role", "owner"],
    ["membershipId", "attacker-membership"],
    ["membership", { role: "owner" }],
    ["userId", "attacker-user"],
    ["selectedOrganization", "attacker-organization"],
    ["status", "proofing"],
    ["readiness", true],
    ["blockers", []],
    ["slotCount", 1],
    ["placementIds", ["attacker-placement"]],
    ["artworkEvidence", { ready: true }],
    ["financialEvidence", { paid: true }],
  ])("rejects the browser-supplied %s field", async (key, value) => {
    const result = await invoke({ ...validInput, [key]: value });

    expect(result).toEqual(validationFailure);
    expect(mocks.context).not.toHaveBeenCalled();
    expect(JSON.stringify(result)).not.toContain(key);
  });

  it("rejects accessor, inherited-enumerable, symbol-keyed, and non-enumerable inputs without invoking accessors", async () => {
    const campaignRead = vi.fn(() => campaignId);
    const accessorInput = { operationId } as Record<string, unknown>;
    Object.defineProperty(accessorInput, "campaignId", {
      enumerable: true,
      get: campaignRead,
    });
    const inheritedInput = Object.assign(
      Object.create({ role: "owner" }) as Record<string, unknown>,
      validInput,
    );
    const symbolInput = {
      ...validInput,
      [Symbol("organization")]: organizationId,
    };
    const nonEnumerableInput = { ...validInput };
    Object.defineProperty(nonEnumerableInput, "campaignId", {
      enumerable: false,
      value: campaignId,
    });

    for (const input of [
      accessorInput,
      inheritedInput,
      symbolInput,
      nonEnumerableInput,
    ]) {
      vi.clearAllMocks();
      const result = await invoke(input);
      expect(result).toEqual(validationFailure);
      expect(mocks.context).not.toHaveBeenCalled();
    }
    expect(campaignRead).not.toHaveBeenCalled();
  });

  it("accepts a deliberate null-prototype input without widening its fields", async () => {
    const { rpc } = arrangeRelease();
    const input = Object.assign(
      Object.create(null) as Record<string, unknown>,
      validInput,
    );

    const result = await invoke(input);

    expect(rpc).toHaveBeenCalledTimes(1);
    expect(result).toEqual({
      ok: true,
      message: "Campaign released and is ready for print.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it.each([
    ["malformed release ID", { production_release_id: "not-a-uuid" }],
    ["wrong campaign ID", { campaign_id: "51000000-0000-4000-8000-000000000001" }],
    ["wrong previous status", { previous_status: "selling" }],
    ["wrong current status", { current_status: "completed" }],
    ["malformed timestamp", { released_at: "August 7, 2026" }],
    ["timestamp without an explicit offset", { released_at: "2026-08-07T12:34:56" }],
    ["invalid replay boolean", { replayed: "false" }],
  ])("rejects a successful RPC row with %s", async (_label, override) => {
    arrangeRelease({ rpcData: [{ ...validRow, ...override }] });

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(result).toEqual(genericFailure);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("rejects every missing RPC result field", async () => {
    for (const field of Object.keys(validRow)) {
      vi.clearAllMocks();
      const row: Record<string, unknown> = { ...validRow };
      delete row[field];
      arrangeRelease({ rpcData: [row] });

      const result = await releaseCampaignToReadyForPrint(validInput);

      expect(result).toEqual(genericFailure);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
  });

  it("rejects empty, multiple, null, primitive, array-row, and extra-field RPC results", async () => {
    for (const rpcData of [
      [],
      [validRow, validRow],
      null,
      "success",
      [null],
      [campaignId],
      [[...Object.values(validRow)]],
      [{ ...validRow, readiness: true }],
    ]) {
      vi.clearAllMocks();
      arrangeRelease({ rpcData });

      const result = await releaseCampaignToReadyForPrint(validInput);

      expect(result).toEqual(genericFailure);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
  });

  it("rejects accessor, inherited, symbol-keyed, and non-enumerable RPC result rows without invoking accessors", async () => {
    const releaseRead = vi.fn(() => productionReleaseId);
    const accessorRow = { ...validRow } as Record<string, unknown>;
    Object.defineProperty(accessorRow, "production_release_id", {
      enumerable: true,
      get: releaseRead,
    });
    const inheritedRow = Object.assign(
      Object.create({ receipt_id: "secret" }) as Record<string, unknown>,
      validRow,
    );
    const symbolRow = {
      ...validRow,
      [Symbol("storage_path")]: "secret/path.pdf",
    };
    const nonEnumerableRow = { ...validRow };
    Object.defineProperty(nonEnumerableRow, "released_at", {
      enumerable: false,
      value: validRow.released_at,
    });

    for (const row of [
      accessorRow,
      inheritedRow,
      symbolRow,
      nonEnumerableRow,
    ]) {
      vi.clearAllMocks();
      arrangeRelease({ rpcData: [row] });

      const result = await releaseCampaignToReadyForPrint(validInput);

      expect(result).toEqual(genericFailure);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
    }
    expect(releaseRead).not.toHaveBeenCalled();
  });

  it("accepts exactly one valid null-prototype RPC result row", async () => {
    arrangeRelease({
      rpcData: [
        Object.assign(
          Object.create(null) as Record<string, unknown>,
          validRow,
        ),
      ],
    });

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(result).toEqual({
      ok: true,
      message: "Campaign released and is ready for print.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it.each([
    ["28000", "AUTH_REQUIRED", "Sign in again to release this campaign."],
    ["42501", "CAMPAIGN_RELEASE_NOT_AUTHORIZED", "You are not authorized to release this campaign."],
    ["42501", "CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID", "You are not authorized to release this campaign."],
    ["22023", "CAMPAIGN_RELEASE_TRUSTED_CONTEXT_INVALID", "You are not authorized to release this campaign."],
    ["22023", "CAMPAIGN_NOT_FOUND", "The campaign is no longer available."],
    ["55000", "CAMPAIGN_RELEASE_SOURCE_STATUS_INVALID", "The campaign must be in proofing before it can be released."],
    ["55000", "CAMPAIGN_ALREADY_RELEASED", "The campaign has already been released. Refresh the page to view its current status."],
    ["55000", "CAMPAIGN_RELEASE_OPERATION_CONFLICT", "This release request conflicts with an earlier operation."],
    ["40001", "CAMPAIGN_RELEASE_CONCURRENT_STATE_CHANGE", "The campaign changed while release was in progress. Refresh the page and try again."],
    ["55000", "CAMPAIGN_RELEASE_CAMPAIGN_DATA_INVALID", "Review the campaign production details before release."],
    ["55000", "CAMPAIGN_RELEASE_NO_SLOTS", "Add campaign slots before releasing the campaign."],
    ["55000", "CAMPAIGN_RELEASE_SLOT_COUNT_MISMATCH", "The campaign slot configuration must be completed before release."],
    ["55000", "CAMPAIGN_RELEASE_SLOT_INCOMPLETE", "Complete every campaign slot before release."],
    ["55000", "CAMPAIGN_RELEASE_UNSUPPORTED_SLOT_STATE", "One or more campaign slots must be resolved before release."],
    ["55000", "CAMPAIGN_RELEASE_HOUSE_AD_UNSUPPORTED", "House-ad slots are not supported for production release."],
    ["55000", "CAMPAIGN_RELEASE_PLACEMENT_CONFLICT", "Resolve conflicting campaign placements before release."],
    ["55000", "CAMPAIGN_RELEASE_RELATIONSHIP_CONFLICT", "Resolve inconsistent campaign placement relationships before release."],
    ["55000", "CAMPAIGN_RELEASE_CATEGORY_CONFLICT", "Resolve campaign category conflicts before release."],
    ["55000", "CAMPAIGN_RELEASE_RESOURCE_LIMIT", "The campaign is too large to verify for production release."],
    ["55000", "CAMPAIGN_RELEASE_ARTWORK_INCOMPLETE", "Complete and release all artwork for print before releasing the campaign."],
    ["55000", "CAMPAIGN_RELEASE_ARTWORK_EVIDENCE_CONFLICT", "Artwork readiness could not be verified. Review the current artwork."],
    ["55000", "CAMPAIGN_RELEASE_PAYMENT_REQUIREMENT_MISSING", "Financial requirements are not ready for production."],
    ["55000", "CAMPAIGN_RELEASE_PAYMENT_NOT_SATISFIED", "Financial requirements are not ready for production."],
    ["55000", "CAMPAIGN_RELEASE_FINANCIAL_EVIDENCE_CONFLICT", "Financial requirements are not ready for production."],
    ["55000", "CAMPAIGN_RELEASE_INVARIANT_FAILURE", "Campaign release could not be completed safely."],
  ])("maps only the exact database pair %s/%s to a safe message", async (
    code,
    databaseMessage,
    safeMessage,
  ) => {
    arrangeRelease({
      rpcError: {
        code,
        message: databaseMessage,
        details: "secret database detail",
        hint: operationId,
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(result).toEqual({
      ok: false,
      message: safeMessage,
      refreshRecommended: false,
    });
    const serialized = JSON.stringify(result);
    expect(serialized).not.toContain(databaseMessage);
    expect(serialized).not.toContain(code);
    expect(serialized).not.toContain(operationId);
    expect(serialized).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it.each([
    ["unknown token", { code: "55000", message: "UNKNOWN_RELEASE_TOKEN" }],
    ["wrong SQLSTATE", { code: "22023", message: "CAMPAIGN_RELEASE_NO_SLOTS" }],
    ["leading whitespace", { code: "55000", message: " CAMPAIGN_RELEASE_NO_SLOTS" }],
    ["trailing whitespace", { code: "55000", message: "CAMPAIGN_RELEASE_NO_SLOTS " }],
    ["case variation", { code: "55000", message: "campaign_release_no_slots" }],
    ["token only in details", { code: "55000", message: "UNKNOWN", details: "CAMPAIGN_RELEASE_NO_SLOTS" }],
    ["non-string SQLSTATE", { code: 55000, message: "CAMPAIGN_RELEASE_NO_SLOTS" }],
    ["non-string message", { code: "55000", message: { token: "CAMPAIGN_RELEASE_NO_SLOTS" } }],
  ])("collapses the %s error near miss to the generic failure", async (_label, rpcError) => {
    arrangeRelease({ rpcError });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(result).toEqual(genericFailure);
    expect(JSON.stringify(result)).not.toContain("CAMPAIGN_RELEASE");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("never renders SQLSTATE, constraint, table, function, payment, artwork, operation, stack, or nested Supabase details", async () => {
    const sensitive = [
      "campaign_production_releases_operation_id_key",
      "campaign_production_releases",
      "release_campaign_to_ready_for_print",
      "receipt-123",
      "$42.15",
      "executive waiver",
      "private/artwork/package.pdf",
      operationId,
      "stack trace line 77",
      "nested Supabase secret",
    ];
    arrangeRelease({
      rpcError: {
        code: "23505",
        message: "duplicate database mutation",
        details: sensitive.join(" | "),
        hint: "SQLSTATE 23505",
        stack: "stack trace line 77",
        nested: { supabase: "nested Supabase secret" },
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const result = await releaseCampaignToReadyForPrint(validInput);

    expect(result).toEqual(genericFailure);
    const serialized = JSON.stringify(result);
    for (const value of ["23505", "duplicate database mutation", ...sensitive]) {
      expect(serialized).not.toContain(value);
    }
    consoleError.mockRestore();
  });

  it("keeps inherited and accessor database error fields generic without invoking accessors", async () => {
    const codeRead = vi.fn(() => "55000");
    const messageRead = vi.fn(() => "CAMPAIGN_RELEASE_NO_SLOTS");
    const accessorError = {};
    Object.defineProperties(accessorError, {
      code: { enumerable: true, get: codeRead },
      message: { enumerable: true, get: messageRead },
    });
    const inheritedError = Object.create({
      code: "55000",
      message: "CAMPAIGN_RELEASE_NO_SLOTS",
    }) as Record<string, unknown>;
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    for (const rpcError of [accessorError, inheritedError]) {
      vi.clearAllMocks();
      arrangeRelease({ rpcError });
      const result = await releaseCampaignToReadyForPrint(validInput);
      expect(result).toEqual(genericFailure);
    }
    expect(codeRead).not.toHaveBeenCalled();
    expect(messageRead).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("contains unexpected trusted-context and RPC dependency failures", async () => {
    mocks.context.mockRejectedValueOnce(
      new Error("secret organization membership failure"),
    );
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);

    const contextFailure = await releaseCampaignToReadyForPrint(validInput);

    expect(contextFailure).toEqual(genericFailure);
    expect(JSON.stringify(contextFailure)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();

    vi.clearAllMocks();
    const rpc = vi.fn().mockRejectedValueOnce(
      new Error("secret RPC stack and database details"),
    );
    mocks.context.mockResolvedValue({ supabase: { rpc }, organizationId });

    const rpcFailure = await releaseCampaignToReadyForPrint(validInput);

    expect(rpcFailure).toEqual(genericFailure);
    expect(JSON.stringify(rpcFailure)).not.toContain("secret");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("returns only the strict public success and failure shapes", async () => {
    arrangeRelease();
    const success = await releaseCampaignToReadyForPrint(validInput);

    vi.clearAllMocks();
    arrangeRelease({
      rpcError: {
        code: "55000",
        message: "CAMPAIGN_RELEASE_INVARIANT_FAILURE",
      },
    });
    const consoleError = vi
      .spyOn(console, "error")
      .mockImplementation(() => undefined);
    const failure = await releaseCampaignToReadyForPrint(validInput);

    expect(Object.keys(success).sort()).toEqual([
      "message",
      "ok",
      "refreshRecommended",
      "replayed",
    ]);
    expect(Object.keys(failure).sort()).toEqual([
      "message",
      "ok",
      "refreshRecommended",
    ]);
    const serialized = JSON.stringify({ success, failure });
    for (const forbidden of [
      productionReleaseId,
      campaignId,
      operationId,
      organizationId,
      membershipId,
      "proofing",
      "released_at",
    ]) {
      expect(serialized).not.toContain(forbidden);
    }
    consoleError.mockRestore();
  });
});

describe("createCampaignProductionPackage", () => {
  const campaignId = "50000000-0000-4000-8000-000000000001";
  const operationId = "60000000-0000-4000-8000-000000000001";
  const productionPackageId = "70000000-0000-4000-8000-000000000001";
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const actorId = "10000000-0000-4000-8000-000000000001";
  const digest = "a".repeat(64);
  const fingerprint = "b".repeat(64);
  const validSpecifications = {
    finishedWidth: "6.25",
    finishedHeight: "9",
    dimensionUnit: "in" as const,
    bleed: "0.125",
    safeMargin: "0.25",
    printedSides: 2,
    colorMode: "CMYK",
    minimumResolutionDpi: 300,
    stockSubstrate: "100 lb gloss cover",
    finishCoating: "Aqueous coating",
    outputProfile: null,
    preferredPrintMethod: "Offset",
    proofType: "Contract proof",
    quantityTolerancePercent: "5",
    productionNotes: null,
  };
  const validInput = {
    campaignId,
    operationId,
    specifications: validSpecifications,
  };
  const validResult = {
    campaignId,
    productionPackageId,
    createdAt: "2026-08-07T12:34:56.789Z",
    assetCount: 4,
    totalAssetBytes: "1234567",
    manifestSha256Checksum: digest,
    packageFingerprintSha256Checksum: fingerprint,
    replayed: false,
  };
  const validationFailure = {
    ok: false,
    message: "Review the production package details.",
    refreshRecommended: false,
  };
  const genericFailure = {
    ok: false,
    message: "Production package could not be created safely.",
    refreshRecommended: false,
  };

  beforeEach(() => {
    vi.clearAllMocks();
    mocks.prepareCampaignProductionPackage.mockReset();
    mocks.prepareCampaignProductionPackage.mockResolvedValue(validResult);
  });

  const invoke = (input: unknown) =>
    createCampaignProductionPackage(
      input as Parameters<typeof createCampaignProductionPackage>[0],
    );

  it("calls only the accepted E2 orchestration once with the validated public input", async () => {
    const result = await createCampaignProductionPackage(validInput);

    expect(mocks.prepareCampaignProductionPackage).toHaveBeenCalledTimes(1);
    expect(mocks.prepareCampaignProductionPackage).toHaveBeenCalledWith({
      campaignId,
      operationId,
      specifications: validSpecifications,
    });
    expect(Object.keys(mocks.prepareCampaignProductionPackage.mock.calls[0][0]).sort()).toEqual([
      "campaignId",
      "operationId",
      "specifications",
    ]);
    expect(mocks.context).not.toHaveBeenCalled();
    expect(mocks.createStorageAdminClient).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    expect(result).toEqual({
      ok: true,
      message: "Production package created successfully.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it("leaves trusted organization and actor derivation inside E2 and forwards no identity claims", async () => {
    await createCampaignProductionPackage(validInput);

    const forwarded = mocks.prepareCampaignProductionPackage.mock.calls[0][0];
    expect(JSON.stringify(forwarded)).not.toContain(organizationId);
    expect(JSON.stringify(forwarded)).not.toContain(actorId);
    expect(Object.keys(forwarded)).not.toEqual(
      expect.arrayContaining(["organizationId", "userId", "membershipId", "role"]),
    );
  });

  it.each([
    ["null", null],
    ["undefined", undefined],
    ["string primitive", campaignId],
    ["number primitive", 1],
    ["boolean primitive", true],
    ["array", [validInput]],
    ["missing campaign", { operationId, specifications: validSpecifications }],
    ["missing operation", { campaignId, specifications: validSpecifications }],
    ["missing specifications", { campaignId, operationId }],
    ["malformed campaign UUID", { ...validInput, campaignId: "not-a-uuid" }],
    ["noncanonical campaign UUID", { ...validInput, campaignId: "ABCDEFAB-0000-4000-8000-000000000001" }],
    ["malformed operation UUID", { ...validInput, operationId: "not-a-uuid" }],
    ["noncanonical operation UUID", { ...validInput, operationId: "ABCDEFAB-0000-4000-8000-000000000002" }],
  ])("rejects %s outer input before E2 orchestration", async (_label, input) => {
    expect(await invoke(input)).toEqual(validationFailure);
    expect(mocks.prepareCampaignProductionPackage).not.toHaveBeenCalled();
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    ["organizationId", organizationId],
    ["userId", actorId],
    ["actorId", actorId],
    ["membershipId", "30000000-0000-4000-8000-000000000001"],
    ["role", "owner"],
    ["status", "ready_for_print"],
    ["releaseId", "80000000-0000-4000-8000-000000000001"],
    ["productionPackageId", productionPackageId],
    ["assetIds", ["90000000-0000-4000-8000-000000000001"]],
    ["storagePath", "private/campaign/package.pdf"],
    ["manifest", { schema: "attacker" }],
    ["manifestSha256Checksum", digest],
    ["packageFingerprintSha256Checksum", fingerprint],
    ["readiness", true],
    ["printingCost", "12.00"],
  ])("rejects browser-supplied outer field %s", async (key, value) => {
    const result = await invoke({ ...validInput, [key]: value });

    expect(result).toEqual(validationFailure);
    expect(mocks.prepareCampaignProductionPackage).not.toHaveBeenCalled();
    expect(JSON.stringify(result)).not.toContain(String(value));
  });

  it("rejects outer accessors, inherited fields, symbols, and non-enumerable fields without invoking accessors", async () => {
    const campaignRead = vi.fn(() => campaignId);
    const accessorInput = { operationId, specifications: validSpecifications } as Record<string, unknown>;
    Object.defineProperty(accessorInput, "campaignId", {
      enumerable: true,
      get: campaignRead,
    });
    const inheritedInput = Object.assign(
      Object.create({ role: "owner" }) as Record<string, unknown>,
      validInput,
    );
    const symbolInput = { ...validInput, [Symbol("actor")]: actorId };
    const nonEnumerableRequired = { ...validInput };
    Object.defineProperty(nonEnumerableRequired, "operationId", {
      enumerable: false,
      value: operationId,
    });
    const nonEnumerableUnexpected = { ...validInput };
    Object.defineProperty(nonEnumerableUnexpected, "organizationId", {
      enumerable: false,
      value: organizationId,
    });

    for (const input of [
      accessorInput,
      inheritedInput,
      symbolInput,
      nonEnumerableRequired,
      nonEnumerableUnexpected,
    ]) {
      vi.clearAllMocks();
      expect(await invoke(input)).toEqual(validationFailure);
      expect(mocks.prepareCampaignProductionPackage).not.toHaveBeenCalled();
    }
    expect(campaignRead).not.toHaveBeenCalled();
  });

  it("accepts null-prototype outer and specification objects", async () => {
    const specifications = Object.assign(
      Object.create(null) as Record<string, unknown>,
      validSpecifications,
    );
    const input = Object.assign(
      Object.create(null) as Record<string, unknown>,
      { campaignId, operationId, specifications },
    );

    expect(await invoke(input)).toEqual({
      ok: true,
      message: "Production package created successfully.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(mocks.prepareCampaignProductionPackage).toHaveBeenCalledTimes(1);
  });

  it.each([
    ["null", null],
    ["primitive", "specifications"],
    ["array", [validSpecifications]],
    ["missing field", (() => {
      const value: Record<string, unknown> = { ...validSpecifications };
      delete value.finishedWidth;
      return value;
    })()],
    ["extra field", { ...validSpecifications, printerId: "attacker" }],
  ])("rejects %s specifications before E2 orchestration", async (_label, specifications) => {
    expect(await invoke({ campaignId, operationId, specifications })).toEqual(validationFailure);
    expect(mocks.prepareCampaignProductionPackage).not.toHaveBeenCalled();
  });

  it("rejects specification accessors, inherited fields, symbols, and non-enumerable fields without invoking accessors", async () => {
    const widthRead = vi.fn(() => "6.25");
    const accessorSpecifications = { ...validSpecifications } as Record<string, unknown>;
    Object.defineProperty(accessorSpecifications, "finishedWidth", {
      enumerable: true,
      get: widthRead,
    });
    const inheritedSpecifications = Object.assign(
      Object.create({ printerId: "attacker" }) as Record<string, unknown>,
      validSpecifications,
    );
    const symbolSpecifications = {
      ...validSpecifications,
      [Symbol("manifest")]: { attacker: true },
    };
    const nonEnumerableSpecifications = { ...validSpecifications };
    Object.defineProperty(nonEnumerableSpecifications, "productionNotes", {
      enumerable: false,
      value: null,
    });

    for (const specifications of [
      accessorSpecifications,
      inheritedSpecifications,
      symbolSpecifications,
      nonEnumerableSpecifications,
    ]) {
      vi.clearAllMocks();
      expect(await invoke({ campaignId, operationId, specifications })).toEqual(validationFailure);
      expect(mocks.prepareCampaignProductionPackage).not.toHaveBeenCalled();
    }
    expect(widthRead).not.toHaveBeenCalled();
  });

  it("delegates manufacturing canonicalization to E2", async () => {
    mocks.prepareCampaignProductionPackage.mockRejectedValue(
      new ProductionPackageError(
        "CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID",
      ),
    );
    const specifications = {
      ...validSpecifications,
      finishedWidth: "01.000",
      colorMode: "<invalid>",
      printedSides: 100,
    };
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createCampaignProductionPackage({
      campaignId,
      operationId,
      specifications,
    });

    expect(mocks.prepareCampaignProductionPackage).toHaveBeenCalledTimes(1);
    expect(mocks.prepareCampaignProductionPackage.mock.calls[0][0].specifications).toEqual(specifications);
    expect(result).toEqual({
      ok: false,
      message: "Production specifications are invalid.",
      refreshRecommended: false,
    });
    consoleError.mockRestore();
  });

  it("returns exact first-creation and replay public successes without internal evidence", async () => {
    const first = await createCampaignProductionPackage(validInput);
    mocks.prepareCampaignProductionPackage.mockResolvedValue({
      ...validResult,
      replayed: true,
    });
    const replay = await createCampaignProductionPackage(validInput);

    expect(first).toEqual({
      ok: true,
      message: "Production package created successfully.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(replay).toEqual({
      ok: true,
      message: "Production package was already created successfully.",
      replayed: true,
      refreshRecommended: true,
    });
    expect(Object.keys(first).sort()).toEqual(["message", "ok", "refreshRecommended", "replayed"]);
    const serialized = JSON.stringify({ first, replay });
    for (const secret of [productionPackageId, digest, fingerprint, campaignId, operationId]) {
      expect(serialized).not.toContain(secret);
    }
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["null", null],
    ["primitive", "success"],
    ["array", [validResult]],
    ["wrong campaign", { ...validResult, campaignId: "51000000-0000-4000-8000-000000000001" }],
    ["malformed package UUID", { ...validResult, productionPackageId: "bad" }],
    ["malformed timestamp", { ...validResult, createdAt: "August 7, 2026" }],
    ["timestamp without offset", { ...validResult, createdAt: "2026-08-07T12:34:56" }],
    ["zero asset count", { ...validResult, assetCount: 0 }],
    ["excess asset count", { ...validResult, assetCount: 25_001 }],
    ["fractional asset count", { ...validResult, assetCount: 1.5 }],
    ["malformed bigint", { ...validResult, totalAssetBytes: "01" }],
    ["zero bigint", { ...validResult, totalAssetBytes: "0" }],
    ["malformed manifest digest", { ...validResult, manifestSha256Checksum: "A".repeat(64) }],
    ["malformed fingerprint", { ...validResult, packageFingerprintSha256Checksum: "b".repeat(63) }],
    ["invalid replay boolean", { ...validResult, replayed: "false" }],
    ["extra field", { ...validResult, storagePath: "private/package.pdf" }],
  ])("fails closed for helper result with %s", async (_label, helperResult) => {
    mocks.prepareCampaignProductionPackage.mockResolvedValue(helperResult);

    expect(await createCampaignProductionPackage(validInput)).toEqual(genericFailure);
  });

  it("fails closed for every missing helper result field", async () => {
    for (const field of Object.keys(validResult)) {
      vi.clearAllMocks();
      const helperResult: Record<string, unknown> = { ...validResult };
      delete helperResult[field];
      mocks.prepareCampaignProductionPackage.mockResolvedValue(helperResult);

      expect(await createCampaignProductionPackage(validInput)).toEqual(genericFailure);
    }
  });

  it("fails closed for accessor, inherited, symbol-keyed, and non-enumerable helper results without invoking accessors", async () => {
    const packageRead = vi.fn(() => productionPackageId);
    const accessorResult = { ...validResult } as Record<string, unknown>;
    Object.defineProperty(accessorResult, "productionPackageId", {
      enumerable: true,
      get: packageRead,
    });
    const inheritedResult = Object.assign(
      Object.create({ storagePath: "private/package.pdf" }) as Record<string, unknown>,
      validResult,
    );
    const symbolResult = { ...validResult, [Symbol("manifest")]: digest };
    const nonEnumerableResult = { ...validResult };
    Object.defineProperty(nonEnumerableResult, "createdAt", {
      enumerable: false,
      value: validResult.createdAt,
    });

    for (const helperResult of [accessorResult, inheritedResult, symbolResult, nonEnumerableResult]) {
      vi.clearAllMocks();
      mocks.prepareCampaignProductionPackage.mockResolvedValue(helperResult);
      expect(await createCampaignProductionPackage(validInput)).toEqual(genericFailure);
    }
    expect(packageRead).not.toHaveBeenCalled();
  });

  it("accepts an exact null-prototype helper result", async () => {
    mocks.prepareCampaignProductionPackage.mockResolvedValue(
      Object.assign(Object.create(null) as Record<string, unknown>, validResult),
    );

    expect(await createCampaignProductionPackage(validInput)).toEqual({
      ok: true,
      message: "Production package created successfully.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it.each([
    ["AUTH_REQUIRED", "Sign in again to create the production package."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID", "You are not authorized to create this production package."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED", "You are not authorized to create this production package."],
    ["CAMPAIGN_NOT_FOUND", "The campaign is no longer available."],
    ["CAMPAIGN_PRODUCTION_RELEASE_REQUIRED", "Release the campaign for production before creating its production package."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_SOURCE_STATUS_INVALID", "The campaign is not ready for production-package creation."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_ALREADY_EXISTS", "A production package already exists. Refresh the page to view its current status."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT", "This production-package request conflicts with an earlier operation."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID", "Production specifications are invalid."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH", "Campaign artwork could not be verified. Review the current artwork."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH", "Campaign artwork storage evidence could not be verified. Review the current artwork."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_CONCURRENT_STATE_CHANGE", "The campaign changed while production-package creation was in progress. Refresh the page and try again."],
    ["CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE", "Production package could not be created safely."],
  ])("maps E2 token %s to a safe message", async (token, message) => {
    mocks.prepareCampaignProductionPackage.mockRejectedValue(
      new ProductionPackageError(token),
    );
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createCampaignProductionPackage(validInput);

    expect(result).toEqual({ ok: false, message, refreshRecommended: false });
    expect(JSON.stringify(result)).not.toContain(token);
    expect(JSON.stringify(result)).not.toContain(operationId);
    consoleError.mockRestore();
  });

  it("does not expose rejected specification, artwork, or Storage evidence", async () => {
    const sensitiveByToken = [
      ["CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID", "Pantone secret 123"],
      ["CAMPAIGN_PRODUCTION_PACKAGE_ARTWORK_MISMATCH", "private-filename.pdf"],
      ["CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH", "private/bucket/path/version-7"],
      ["CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT", operationId],
    ] as const;
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    for (const [token, sensitive] of sensitiveByToken) {
      vi.clearAllMocks();
      const error = new ProductionPackageError(token) as Error & { details?: string };
      error.details = sensitive;
      mocks.prepareCampaignProductionPackage.mockRejectedValue(error);
      const result = await createCampaignProductionPackage(validInput);
      expect(JSON.stringify(result)).not.toContain(sensitive);
    }
    consoleError.mockRestore();
  });

  it("collapses unknown, near-match, and non-E2 errors to the generic failure", async () => {
    const errors = [
      new ProductionPackageError("UNKNOWN_PACKAGE_TOKEN"),
      new ProductionPackageError(" CAMPAIGN_NOT_FOUND"),
      new ProductionPackageError("CAMPAIGN_NOT_FOUND "),
      new ProductionPackageError("campaign_not_found"),
      new Error("CAMPAIGN_NOT_FOUND"),
      { message: "CAMPAIGN_NOT_FOUND" },
      null,
    ];
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    for (const error of errors) {
      vi.clearAllMocks();
      mocks.prepareCampaignProductionPackage.mockRejectedValue(error);
      expect(await createCampaignProductionPackage(validInput)).toEqual(genericFailure);
    }
    consoleError.mockRestore();
  });

  it("never returns raw SQLSTATE, RPC, table, constraint, Storage, UUID, stack, or provider data", async () => {
    const sensitive = [
      "SQLSTATE 23505",
      "finalize_campaign_production_package",
      "campaign_production_packages_operation_id_key",
      "campaign_production_package_assets",
      "private/artwork/source.pdf",
      "storage-object-version-9",
      "90000000-0000-4000-8000-000000000001",
      productionPackageId,
      operationId,
      "stack trace line 77",
      "nested provider secret",
    ];
    const error = new Error("raw package failure") as Error & Record<string, unknown>;
    error.details = sensitive.join(" | ");
    error.stack = "stack trace line 77";
    error.provider = { nested: "nested provider secret" };
    mocks.prepareCampaignProductionPackage.mockRejectedValue(error);
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await createCampaignProductionPackage(validInput);

    expect(result).toEqual(genericFailure);
    const serialized = JSON.stringify(result);
    for (const value of ["raw package failure", ...sensitive]) {
      expect(serialized).not.toContain(value);
    }
    consoleError.mockRestore();
  });

  it("returns only strict public success and failure shapes and never revalidates", async () => {
    const success = await createCampaignProductionPackage(validInput);
    mocks.prepareCampaignProductionPackage.mockRejectedValue(
      new Error("secret dependency failure"),
    );
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);
    const failure = await createCampaignProductionPackage(validInput);

    expect(Object.keys(success).sort()).toEqual(["message", "ok", "refreshRecommended", "replayed"]);
    expect(Object.keys(failure).sort()).toEqual(["message", "ok", "refreshRecommended"]);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    expect(JSON.stringify({ success, failure })).not.toContain("secret");
    consoleError.mockRestore();
  });
});

describe("submitCampaignToPrinter", () => {
  const campaignId = "50000000-0000-4000-8000-000000000001";
  const operationId = "60000000-0000-4000-8000-000000000001";
  const organizationId = "20000000-0000-4000-8000-000000000001";
  const membershipId = "30000000-0000-4000-8000-000000000001";
  const actorId = "10000000-0000-4000-8000-000000000001";
  const validInput = {
    campaignId,
    operationId,
    submissionMethod: "secure_file_transfer" as const,
    printerName: "Atlas Print House",
    externalReference: "JOB-2048",
  };
  const validRow = {
    campaign_id: campaignId,
    previous_status: "ready_for_print",
    current_status: "sent_to_printer",
    submitted_at: "2026-08-07T21:30:00.123+00:00",
    submission_method: "secure_file_transfer",
    printer_name: "Atlas Print House",
    external_reference: "JOB-2048",
    replayed: false,
  };
  const validationFailure = {
    ok: false,
    message: "Printer submission information is invalid.",
    refreshRecommended: false,
  };
  const genericFailure = {
    ok: false,
    message: "Campaign could not be submitted to the printer safely.",
    refreshRecommended: false,
  };

  function arrange(data: unknown = [validRow], error: unknown = null) {
    const rpc = vi.fn().mockResolvedValue({ data, error });
    const from = vi.fn();
    mocks.context.mockResolvedValue({
      supabase: { rpc, from },
      organizationId,
      user: { id: actorId },
      membership: { id: membershipId, role: "salesperson" },
    });
    return { rpc, from };
  }

  const invoke = (input: unknown) =>
    submitCampaignToPrinter(
      input as Parameters<typeof submitCampaignToPrinter>[0],
    );

  beforeEach(() => {
    vi.clearAllMocks();
    arrange();
  });

  it("derives the trusted organization and invokes only the dedicated RPC once", async () => {
    const { rpc, from } = arrange();

    expect(await submitCampaignToPrinter(validInput)).toEqual({
      ok: true,
      message: "Campaign submitted to printer successfully.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(mocks.context).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("submit_campaign_to_printer", {
      p_org_id: organizationId,
      p_campaign_id: campaignId,
      p_operation_id: operationId,
      p_submission_method: "secure_file_transfer",
      p_printer_name: "Atlas Print House",
      p_external_reference: "JOB-2048",
    });
    expect(Object.keys(rpc.mock.calls[0][1]).sort()).toEqual([
      "p_campaign_id",
      "p_external_reference",
      "p_operation_id",
      "p_org_id",
      "p_printer_name",
      "p_submission_method",
    ]);
    expect(from).not.toHaveBeenCalled();
    expect(mocks.createClient).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("does not perform an application role precheck", async () => {
    const { rpc } = arrange();
    mocks.context.mockResolvedValue({
      supabase: { rpc },
      organizationId,
      user: { id: actorId },
      membership: { id: membershipId, role: "salesperson" },
    });

    await submitCampaignToPrinter(validInput);

    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it.each([
    ["null", null],
    ["undefined", undefined],
    ["string primitive", "submission"],
    ["number primitive", 7],
    ["boolean primitive", false],
    ["array", [validInput]],
    ["missing campaign", { ...validInput, campaignId: undefined }],
    ["missing operation", { ...validInput, operationId: undefined }],
    ["missing method", { ...validInput, submissionMethod: undefined }],
    ["missing printer name", { ...validInput, printerName: undefined }],
    ["missing external reference", (() => {
      const value: Record<string, unknown> = { ...validInput };
      delete value.externalReference;
      return value;
    })()],
  ])("rejects %s exact-shape input before trusted context", async (_label, input) => {
    expect(await invoke(input)).toEqual(validationFailure);
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    ["organizationId", organizationId],
    ["userId", actorId],
    ["actorId", actorId],
    ["membershipId", membershipId],
    ["role", "owner"],
    ["status", "ready_for_print"],
    ["sourceStatus", "ready_for_print"],
    ["targetStatus", "sent_to_printer"],
    ["productionReleaseId", "70000000-0000-4000-8000-000000000001"],
    ["productionPackageId", "80000000-0000-4000-8000-000000000001"],
    ["submissionEvidenceId", "90000000-0000-4000-8000-000000000001"],
    ["requestFingerprint", "a".repeat(64)],
    ["submittedAt", validRow.submitted_at],
    ["auditDetails", { attacker: true }],
    ["packageHashes", ["b".repeat(64)]],
    ["printingCost", "1250.00"],
    ["storagePath", "private/package.pdf"],
  ])("rejects browser-supplied field %s", async (key, value) => {
    expect(await invoke({ ...validInput, [key]: value })).toEqual(
      validationFailure,
    );
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("rejects outer accessors, inherited fields, symbols, and non-enumerable fields without reading accessors", async () => {
    const campaignRead = vi.fn(() => campaignId);
    const accessor = { ...validInput } as Record<string, unknown>;
    Object.defineProperty(accessor, "campaignId", {
      enumerable: true,
      get: campaignRead,
    });
    const inherited = Object.assign(
      Object.create({ role: "owner" }) as Record<string, unknown>,
      validInput,
    );
    const symbol = { ...validInput, [Symbol("actor")]: actorId };
    const nonEnumerableRequired = { ...validInput };
    Object.defineProperty(nonEnumerableRequired, "externalReference", {
      enumerable: false,
      value: "JOB-2048",
    });
    const nonEnumerableExtra = { ...validInput };
    Object.defineProperty(nonEnumerableExtra, "organizationId", {
      enumerable: false,
      value: organizationId,
    });

    for (const value of [
      accessor,
      inherited,
      symbol,
      nonEnumerableRequired,
      nonEnumerableExtra,
    ]) {
      vi.clearAllMocks();
      expect(await invoke(value)).toEqual(validationFailure);
      expect(mocks.context).not.toHaveBeenCalled();
    }
    expect(campaignRead).not.toHaveBeenCalled();
  });

  it("accepts a null-prototype exact input", async () => {
    const input = Object.assign(
      Object.create(null) as Record<string, unknown>,
      validInput,
    );

    expect(await invoke(input)).toEqual({
      ok: true,
      message: "Campaign submitted to printer successfully.",
      replayed: false,
      refreshRecommended: true,
    });
  });

  it.each([
    ["malformed campaign", { ...validInput, campaignId: "not-a-uuid" }],
    ["uppercase campaign", { ...validInput, campaignId: "ABCDEFAB-0000-4000-8000-000000000001" }],
    ["malformed operation", { ...validInput, operationId: "not-a-uuid" }],
    ["uppercase operation", { ...validInput, operationId: "ABCDEFAB-0000-4000-8000-000000000002" }],
  ])("rejects %s UUID before RPC invocation", async (_label, input) => {
    expect(await invoke(input)).toEqual(validationFailure);
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each(["email", "printer_portal", "secure_file_transfer", "other"] as const)(
    "accepts the exact %s submission method",
    async (submissionMethod) => {
      const { rpc } = arrange([
        { ...validRow, submission_method: submissionMethod },
      ]);

      const result = await submitCampaignToPrinter({
        ...validInput,
        submissionMethod,
      });

      expect(result.ok).toBe(true);
      expect(rpc).toHaveBeenCalledWith(
        "submit_campaign_to_printer",
        expect.objectContaining({ p_submission_method: submissionMethod }),
      );
    },
  );

  it.each([
    ["unknown", "courier"],
    ["title case", "Email"],
    ["uppercase", "EMAIL"],
    ["leading whitespace", " email"],
    ["trailing whitespace", "email "],
    ["empty", ""],
    ["non-string", 1],
  ])("rejects %s submission method", async (_label, submissionMethod) => {
    expect(await invoke({ ...validInput, submissionMethod })).toEqual(
      validationFailure,
    );
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    ["blank", "   \t"],
    ["wrong type", 123],
    ["overlong", "P".repeat(161)],
    ["NUL", "Printer\u0000Name"],
    ["control", "Printer\u007fName"],
  ])("rejects %s printer name at the action boundary", async (_label, printerName) => {
    expect(await invoke({ ...validInput, printerName })).toEqual(
      validationFailure,
    );
    expect(mocks.context).not.toHaveBeenCalled();
    expect(JSON.stringify(await invoke({ ...validInput, printerName }))).not.toContain(
      String(printerName),
    );
  });

  it("forwards valid printer text unchanged for E4 canonicalization", async () => {
    const printerName = "  Atlas ＜Print＞  ";
    const { rpc } = arrange([
      { ...validRow, printer_name: "Atlas <Print>" },
    ]);

    await submitCampaignToPrinter({ ...validInput, printerName });

    expect(rpc.mock.calls[0][1].p_printer_name).toBe(printerName);
  });

  it.each([
    ["null", null],
    ["string", "PORTAL-77"],
    ["empty string", ""],
  ])("forwards %s external reference deterministically", async (_label, externalReference) => {
    const resultReference = externalReference === "" ? null : externalReference;
    const { rpc } = arrange([
      { ...validRow, external_reference: resultReference },
    ]);

    expect(await submitCampaignToPrinter({ ...validInput, externalReference })).toMatchObject({
      ok: true,
    });
    expect(rpc.mock.calls[0][1].p_external_reference).toBe(externalReference);
  });

  it.each([undefined, 1, false, {}, []])(
    "rejects invalid external reference %j",
    async (externalReference) => {
      expect(await invoke({ ...validInput, externalReference })).toEqual(
        validationFailure,
      );
      expect(mocks.context).not.toHaveBeenCalled();
    },
  );

  it("returns exact first and replay success shapes without internal metadata", async () => {
    const first = await submitCampaignToPrinter(validInput);
    arrange([{ ...validRow, replayed: true }]);
    const replay = await submitCampaignToPrinter(validInput);

    expect(first).toEqual({
      ok: true,
      message: "Campaign submitted to printer successfully.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(replay).toEqual({
      ok: true,
      message: "Campaign was already submitted to the printer successfully.",
      replayed: true,
      refreshRecommended: true,
    });
    expect(Object.keys(first).sort()).toEqual([
      "message",
      "ok",
      "refreshRecommended",
      "replayed",
    ]);
    const serialized = JSON.stringify({ first, replay });
    for (const secret of [
      campaignId,
      operationId,
      organizationId,
      membershipId,
      actorId,
      "Atlas Print House",
      "JOB-2048",
      validRow.submitted_at,
    ]) {
      expect(serialized).not.toContain(secret);
    }
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it("accepts authoritative historical replay without reading current campaign state", async () => {
    const { rpc, from } = arrange([{ ...validRow, replayed: true }]);

    expect(await submitCampaignToPrinter(validInput)).toMatchObject({
      ok: true,
      replayed: true,
    });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(from).not.toHaveBeenCalled();
  });

  it.each([
    ["null", null],
    ["primitive", "success"],
    ["non-array object", validRow],
    ["zero rows", []],
    ["multiple rows", [validRow, validRow]],
    ["wrong campaign", [{ ...validRow, campaign_id: "51000000-0000-4000-8000-000000000001" }]],
    ["noncanonical campaign", [{ ...validRow, campaign_id: "ABCDEFAB-0000-4000-8000-000000000001" }]],
    ["wrong previous status", [{ ...validRow, previous_status: "proofing" }]],
    ["wrong current status", [{ ...validRow, current_status: "ready_for_print" }]],
    ["malformed timestamp", [{ ...validRow, submitted_at: "August 7, 2026" }]],
    ["timestamp without offset", [{ ...validRow, submitted_at: "2026-08-07T21:30:00" }]],
    ["invalid method", [{ ...validRow, submission_method: "Email" }]],
    ["blank printer", [{ ...validRow, printer_name: " " }]],
    ["overlong printer", [{ ...validRow, printer_name: "P".repeat(161) }]],
    ["control printer", [{ ...validRow, printer_name: "Printer\u0000" }]],
    ["HTML printer", [{ ...validRow, printer_name: "<Printer>" }]],
    ["invalid external type", [{ ...validRow, external_reference: 7 }]],
    ["empty authoritative external reference", [{ ...validRow, external_reference: "" }]],
    ["overlong external reference", [{ ...validRow, external_reference: "R".repeat(201) }]],
    ["invalid replay", [{ ...validRow, replayed: "false" }]],
    ["extra field", [{ ...validRow, submission_id: "90000000-0000-4000-8000-000000000001" }]],
  ])("fails closed for malformed RPC success: %s", async (_label, data) => {
    arrange(data);

    expect(await submitCampaignToPrinter(validInput)).toEqual(genericFailure);
  });

  it("fails closed for every missing RPC result field", async () => {
    for (const field of Object.keys(validRow)) {
      vi.clearAllMocks();
      const row: Record<string, unknown> = { ...validRow };
      delete row[field];
      arrange([row]);

      expect(await submitCampaignToPrinter(validInput)).toEqual(genericFailure);
    }
  });

  it("rejects accessor, inherited, symbol, and non-enumerable RPC rows without reading accessors", async () => {
    const printerRead = vi.fn(() => "Atlas Print House");
    const accessor = { ...validRow } as Record<string, unknown>;
    Object.defineProperty(accessor, "printer_name", {
      enumerable: true,
      get: printerRead,
    });
    const inherited = Object.assign(
      Object.create({ submission_id: operationId }) as Record<string, unknown>,
      validRow,
    );
    const symbol = { ...validRow, [Symbol("fingerprint")]: "a".repeat(64) };
    const nonEnumerable = { ...validRow };
    Object.defineProperty(nonEnumerable, "submitted_at", {
      enumerable: false,
      value: validRow.submitted_at,
    });

    for (const row of [accessor, inherited, symbol, nonEnumerable]) {
      vi.clearAllMocks();
      arrange([row]);
      expect(await submitCampaignToPrinter(validInput)).toEqual(genericFailure);
    }
    expect(printerRead).not.toHaveBeenCalled();
  });

  it("accepts an exact null-prototype authoritative row", async () => {
    arrange([
      Object.assign(Object.create(null) as Record<string, unknown>, validRow),
    ]);

    expect(await submitCampaignToPrinter(validInput)).toMatchObject({
      ok: true,
      replayed: false,
    });
  });

  it.each([
    ["28000", "AUTH_REQUIRED", "Sign in again to submit this campaign to a printer."],
    ["22023", "CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID", "You are not authorized to submit this campaign to a printer."],
    ["42501", "CAMPAIGN_PRINTER_SUBMISSION_TRUSTED_CONTEXT_INVALID", "You are not authorized to submit this campaign to a printer."],
    ["42501", "CAMPAIGN_PRINTER_SUBMISSION_NOT_AUTHORIZED", "You are not authorized to submit this campaign to a printer."],
    ["22023", "CAMPAIGN_PRINTER_SUBMISSION_INVALID", "Printer submission information is invalid."],
    ["22023", "CAMPAIGN_NOT_FOUND", "The campaign is no longer available."],
    ["55000", "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED", "A valid production package is required before printer submission."],
    ["55000", "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE", "A valid production package is required before printer submission."],
    ["55000", "CAMPAIGN_PRINTER_SUBMISSION_SOURCE_STATUS_INVALID", "The campaign is not ready for printer submission."],
    ["55000", "CAMPAIGN_PRINTER_SUBMISSION_OPERATION_CONFLICT", "This printer-submission request conflicts with an earlier operation."],
    ["55000", "CAMPAIGN_ALREADY_SUBMITTED_TO_PRINTER", "This campaign has already been submitted to a printer."],
    ["40001", "CAMPAIGN_PRINTER_SUBMISSION_CONCURRENT_STATE_CHANGE", "The campaign changed while printer submission was in progress. Refresh the page and try again."],
    ["55000", "CAMPAIGN_PRINTER_SUBMISSION_INVARIANT_FAILURE", "Campaign could not be submitted to the printer safely."],
    ["55000", "CAMPAIGN_PRINTER_SUBMISSION_REQUIRED", "Campaign could not be submitted to the printer safely."],
    ["55000", "CAMPAIGN_PRINTER_SUBMISSION_RPC_REQUIRED", "Campaign could not be submitted to the printer safely."],
  ])("maps safe RPC token %s/%s", async (code, token, message) => {
    arrange(null, { code, message: token });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const result = await submitCampaignToPrinter(validInput);

    expect(result).toEqual({ ok: false, message, refreshRecommended: false });
    expect(JSON.stringify(result)).not.toContain(token);
    consoleError.mockRestore();
  });

  it("rejects known-token near matches and SQLSTATE mismatches", async () => {
    const errors = [
      { code: "55000", message: "AUTH_REQUIRED" },
      { code: "28000", message: " AUTH_REQUIRED" },
      { code: "28000", message: "AUTH_REQUIRED " },
      { code: "28000", message: "auth_required" },
      new Error("AUTH_REQUIRED"),
      { message: "AUTH_REQUIRED" },
      null,
    ];
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    for (const error of errors) {
      vi.clearAllMocks();
      arrange(null, error);
      expect(await submitCampaignToPrinter(validInput)).toEqual(genericFailure);
    }
    consoleError.mockRestore();
  });

  it("redacts raw RPC and thrown errors including nested provider metadata", async () => {
    const secrets = [
      "SQLSTATE 23505",
      "submit_campaign_to_printer",
      "campaign_printer_submissions_operation_id_key",
      "campaign_printer_submissions",
      "70000000-0000-4000-8000-000000000001",
      "80000000-0000-4000-8000-000000000001",
      "90000000-0000-4000-8000-000000000001",
      operationId,
      membershipId,
      "request-fingerprint-secret",
      "Atlas Print House",
      "JOB-2048",
      "stack trace line 77",
      "nested provider secret",
    ];
    const rawError = {
      code: "P0001",
      message: secrets.join(" | "),
      details: { provider: "nested provider secret" },
    };
    arrange(null, rawError);
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const rpcFailure = await submitCampaignToPrinter(validInput);
    const thrown = new Error(secrets.join(" | ")) as Error & Record<string, unknown>;
    thrown.stack = "stack trace line 77";
    thrown.provider = { nested: "nested provider secret" };
    mocks.context.mockRejectedValue(thrown);
    const thrownFailure = await submitCampaignToPrinter(validInput);

    expect(rpcFailure).toEqual(genericFailure);
    expect(thrownFailure).toEqual(genericFailure);
    const serialized = JSON.stringify({ rpcFailure, thrownFailure });
    for (const secret of secrets) expect(serialized).not.toContain(secret);
    consoleError.mockRestore();
  });

  it("never generates an operation ID or revalidates", async () => {
    const randomUuid = vi.spyOn(crypto, "randomUUID");

    await submitCampaignToPrinter(validInput);

    expect(randomUuid).not.toHaveBeenCalled();
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    randomUuid.mockRestore();
  });
});

describe("production closeout actions", () => {
  const campaignId = "51000000-0000-4000-8000-000000000001";
  const operationId = "61000000-0000-4000-8000-000000000001";
  const organizationId = "21000000-0000-4000-8000-000000000001";
  const fulfillmentInput = {
    campaignId, operationId, fulfillmentKind: "mailed" as const,
    occurredAt: "2026-08-19T14:00:00Z", actualQuantity: 1000,
    confirmationSource: "  Mail house manifest  ", evidenceReference: " DROP-42 ",
    discrepancyNote: null,
  };
  const fulfillmentRow = {
    campaign_id: campaignId, previous_status: "sent_to_printer",
    current_status: "mailed_or_published", fulfillment_kind: "mailed",
    occurred_at: "2026-08-19T14:00:00.000Z", actual_quantity: 1000,
    confirmation_source: "Mail house manifest", evidence_reference: "DROP-42",
    discrepancy_note: null, replayed: false,
  };

  function arrange(data: unknown, error: unknown = null) {
    const rpc = vi.fn().mockResolvedValue({ data, error });
    mocks.context.mockResolvedValue({
      supabase: { rpc }, organizationId,
      membership: { id: "31000000-0000-4000-8000-000000000001", role: "owner" },
    });
    return rpc;
  }

  beforeEach(() => vi.clearAllMocks());

  it("normalizes fulfillment evidence and calls only the dedicated RPC", async () => {
    const rpc = arrange([fulfillmentRow]);
    expect(await recordCampaignFulfillment(fulfillmentInput)).toMatchObject({ ok: true, replayed: false });
    expect(rpc).toHaveBeenCalledWith("record_campaign_fulfillment", {
      p_org_id: organizationId, p_campaign_id: campaignId, p_operation_id: operationId,
      p_fulfillment_kind: "mailed", p_occurred_at: "2026-08-19T14:00:00.000Z",
      p_actual_quantity: 1000, p_confirmation_source: "Mail house manifest",
      p_evidence_reference: "DROP-42", p_discrepancy_note: null,
    });
    expect(rpc.mock.calls.map(([name]) => name)).not.toContain("transition_campaign_status");
  });

  it("preserves exact replay and redacts stale/internal errors", async () => {
    arrange([{ ...fulfillmentRow, replayed: true }]);
    expect(await recordCampaignFulfillment(fulfillmentInput)).toMatchObject({ ok: true, replayed: true });
    arrange(null, { code: "55000", message: "CAMPAIGN_PRODUCTION_PACKAGE_STALE", details: "storage/private" });
    const result = await recordCampaignFulfillment(fulfillmentInput);
    expect(result).toEqual({ ok: false, message: "The submitted production package needs investigation before closeout can continue.", refreshRecommended: false });
    expect(JSON.stringify(result)).not.toContain("storage/private");
  });

  it("rejects malformed evidence before resolving trusted context", async () => {
    const result = await recordCampaignFulfillment({ ...fulfillmentInput, evidenceReference: "<secret>" });
    expect(result.ok).toBe(false);
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it("completes through the dedicated atomic RPC and validates its exact result", async () => {
    const rpc = arrange([{
      campaign_id: campaignId, previous_status: "mailed_or_published",
      current_status: "completed", completed_at: "2026-08-19T15:00:00Z",
      completed_placement_count: 2, replayed: false,
    }]);
    expect(await completeCampaignCloseout({ campaignId, operationId })).toMatchObject({ ok: true, replayed: false });
    expect(rpc).toHaveBeenCalledWith("complete_campaign_closeout", {
      p_org_id: organizationId, p_campaign_id: campaignId, p_operation_id: operationId,
    });
    expect(rpc.mock.calls.map(([name]) => name)).not.toContain("transition_campaign_status");
  });
});

describe("campaign renewal opportunity action", () => {
  const organizationId = "22000000-0000-4000-8000-000000000001";
  const operationId = "62000000-0000-4000-8000-000000000001";
  const candidateKey = `ccn1_${"a".repeat(64)}`;
  const opportunityKey = `cc1_${"b".repeat(64)}`;
  const input = { candidateKey, operationId, nextFollowUpOn: "2026-08-25" };
  const row = {
    opportunity_key: opportunityKey,
    advertiser_name: "Atlas Dental",
    source_campaign_name: "Summer Guide",
    next_follow_up_on: "2026-08-25",
    assigned_owner_name: "Morgan Lee",
    replayed: false,
  };

  function arrange(data: unknown, error: unknown = null) {
    const rpc = vi.fn().mockResolvedValue({ data, error });
    mocks.context.mockResolvedValue({
      organizationId,
      membership: { role: "owner" },
      supabase: { rpc },
    });
    return rpc;
  }

  beforeEach(() => vi.clearAllMocks());

  it("calls only the dedicated RPC with the exact trusted-context payload", async () => {
    const rpc = arrange([row]);

    await expect(createCampaignRenewalOpportunity(input)).resolves.toEqual({
      ok: true,
      message: "Renewal follow-up started.",
      replayed: false,
      refreshRecommended: true,
    });
    expect(rpc).toHaveBeenCalledWith("create_campaign_renewal_opportunity", {
      p_org_id: organizationId,
      p_candidate_key: candidateKey,
      p_operation_id: operationId,
      p_next_follow_up_on: "2026-08-25",
    });
    expect(mocks.revalidatePath.mock.calls).toEqual([
      ["/dashboard"],
      ["/pipeline"],
    ]);
  });

  it("preserves authoritative replay behavior", async () => {
    arrange([{ ...row, replayed: true }]);

    await expect(createCampaignRenewalOpportunity(input)).resolves.toEqual({
      ok: true,
      message: "Renewal follow-up was already started successfully.",
      replayed: true,
      refreshRecommended: true,
    });
  });

  it.each([
    ["bad candidate", { ...input, candidateKey: "not-opaque" }],
    ["bad operation", { ...input, operationId: "not-a-uuid" }],
    ["noncanonical date", { ...input, nextFollowUpOn: "2026-8-25" }],
    ["impossible date", { ...input, nextFollowUpOn: "2026-02-30" }],
    ["extra authority", { ...input, role: "owner" }],
  ])("rejects %s before resolving context", async (_label, candidate) => {
    await expect(createCampaignRenewalOpportunity(candidate as never)).resolves.toMatchObject({
      ok: false,
      refreshRecommended: false,
    });
    expect(mocks.context).not.toHaveBeenCalled();
  });

  it.each([
    ["changed operation", "55000", "RENEWAL_OPERATION_CONFLICT", "conflicts with an earlier renewal operation"],
    ["active renewal", "55000", "RENEWAL_ALREADY_ACTIVE", "already active"],
    ["concurrent change", "40001", "RENEWAL_CONCURRENT_STATE_CHANGE", "changed. Refresh"],
    ["stale candidate", "42501", "NOT_AUTHORIZED", "no longer available"],
  ])("maps %s without exposing database details", async (_label, code, message, expected) => {
    arrange(null, { code, message, details: "private placement identifier" });

    const result = await createCampaignRenewalOpportunity(input);

    expect(result).toMatchObject({ ok: false, refreshRecommended: false });
    expect(result.message).toContain(expected);
    expect(JSON.stringify(result)).not.toContain("private placement identifier");
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });

  it.each([
    ["extra result key", [{ ...row, organization_id: organizationId }]],
    ["raw opportunity key", [{ ...row, opportunity_key: organizationId }]],
    ["unsafe display text", [{ ...row, advertiser_name: `Advertiser ${organizationId}` }]],
    ["invalid result date", [{ ...row, next_follow_up_on: "2026-02-30" }]],
    ["multiple rows", [row, row]],
  ])("fails closed for %s", async (_label, data) => {
    arrange(data);

    const result = await createCampaignRenewalOpportunity(input);

    expect(result).toEqual({
      ok: false,
      message: "Renewal follow-up could not be started safely.",
      refreshRecommended: false,
    });
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
  });
});
