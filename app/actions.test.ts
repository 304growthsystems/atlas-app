import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  createClient: vi.fn(),
  redirect: vi.fn(),
  revalidatePath: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/supabase/server", () => ({ createClient: mocks.createClient }));
vi.mock("next/cache", () => ({ revalidatePath: mocks.revalidatePath }));
vi.mock("next/navigation", () => ({ redirect: mocks.redirect }));

import { abandonArtworkAssetUpload, createAdvertiser, createCampaign, finalizeArtworkAssetUpload, recordPlacementArtworkVersion, requestPlacementArtwork, reserveArtworkAssetUpload, transitionArtwork } from "./actions";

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
    artworkStatus = "received",
    lookupError = null,
    opportunityLookupError = null,
    opportunityMissing = false,
    rpcError = null,
    rpcData = [{ authoritative_placement_id: "80000000-0000-4000-8000-000000000001", campaign_id: "50000000-0000-4000-8000-000000000001", artwork_status: "revision_required" }],
  }: { role?: string; membershipId?: string; placementAssignedMembershipId?: string; opportunityAssignedMembershipId?: string; opportunityId?: string; artworkStatus?: string; lookupError?: unknown; opportunityLookupError?: unknown; opportunityMissing?: boolean; rpcError?: unknown; rpcData?: unknown } = {}) {
    const rpc = vi.fn().mockResolvedValue({ data: rpcData, error: rpcError });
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

  it("sends the active organization and placement to the authoritative RPC", async () => {
    const { rpc } = arrangeContext();

    await transitionArtwork({}, artworkForm());

    expect(rpc).toHaveBeenCalledWith("transition_artwork_status", {
      org_id: "20000000-0000-4000-8000-000000000001",
      placement_id: "80000000-0000-4000-8000-000000000001",
      new_status: "revision_required",
    });
  });

  it("does not permit dedicated workflow edges through the generic action", async () => {
    const { rpc } = arrangeContext({ artworkStatus: "not_requested" });

    const state = await transitionArtwork({}, artworkForm({ status: "requested" }));

    expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("denies unauthorized application-level transitions before the RPC", async () => {
    const { rpc } = arrangeContext({ role: "finance" });

    const state = await transitionArtwork({}, artworkForm());

    expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("allows a salesperson assigned through the linked opportunity precheck", async () => {
    const membershipId = "30000000-0000-4000-8000-000000000010";
    const { rpc, opportunityEqOrganization, opportunityEqOpportunity } = arrangeContext({
      role: "salesperson",
      membershipId,
      placementAssignedMembershipId: "30000000-0000-4000-8000-000000000003",
      opportunityAssignedMembershipId: membershipId,
      opportunityId: "70000000-0000-4000-8000-000000000010",
    });

    await transitionArtwork({}, artworkForm());

    expect(opportunityEqOrganization).toHaveBeenCalledWith("organization_id", "20000000-0000-4000-8000-000000000001");
    expect(opportunityEqOpportunity).toHaveBeenCalledWith("id", "70000000-0000-4000-8000-000000000010");
    expect(rpc).toHaveBeenCalledTimes(1);
  });

  it("does not broaden assignment when the linked opportunity is not in the active organization", async () => {
    const { rpc } = arrangeContext({
      role: "salesperson",
      membershipId: "30000000-0000-4000-8000-000000000010",
      placementAssignedMembershipId: "30000000-0000-4000-8000-000000000003",
      opportunityMissing: true,
    });

    const state = await transitionArtwork({}, artworkForm());

    expect(state).toEqual({ message: "Invalid artwork status request." });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("maps database errors without leaking details", async () => {
    const { rpc } = arrangeContext({ rpcError: { message: "INVALID_ARTWORK_TRANSITION internal details" } });
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

    const state = await transitionArtwork({}, artworkForm());

    expect(state).toEqual({ message: "That artwork status transition is not permitted." });
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(mocks.revalidatePath).not.toHaveBeenCalled();
    consoleError.mockRestore();
  });

  it("revalidates artwork and campaign paths after success", async () => {
    arrangeContext();

    await expect(transitionArtwork({}, artworkForm())).resolves.toEqual({
      success: true,
      message: "Artwork moved to revision required.",
    });

    expect(mocks.revalidatePath).toHaveBeenCalledWith("/artwork");
    expect(mocks.revalidatePath).toHaveBeenCalledWith("/campaigns/50000000-0000-4000-8000-000000000001");
    expect(mocks.redirect).not.toHaveBeenCalled();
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

  const validAsset = {
    asset_role: "front",
    storage_bucket: "artwork",
    storage_object_path: "placement/front.png",
    original_filename: "front.png",
    mime_type: "image/png",
    byte_size: 2048,
    sha256_checksum: "a".repeat(64),
    metadata: { width_px: 1200 },
  };

  const versionForm = (overrides: Record<string, string | undefined> = {}) => {
    const form = new FormData();
    Object.entries({
      placementId: "80000000-0000-4000-8000-000000000001",
      submissionSource: "staff_entered",
      notes: "  Initial receipt  ",
      assets: JSON.stringify([validAsset]),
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

      expect(rpc).toHaveBeenCalledTimes(1);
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
      expect(rpc).not.toHaveBeenCalled();
    });

    it("denies unresolved placements safely before the request RPC", async () => {
      const { rpc } = arrangeContext({ lookupError: null });
      mocks.context.mockResolvedValueOnce({ supabase: { from: vi.fn(() => ({ select: vi.fn(() => ({ eq: vi.fn(() => ({ eq: vi.fn(() => ({ maybeSingle: vi.fn().mockResolvedValue({ data: null, error: null }) })) })) })) })), rpc }, organizationId: "20000000-0000-4000-8000-000000000001", membership: { id: "30000000-0000-4000-8000-000000000001", role: "owner" } });

      const state = await requestPlacementArtwork({}, requestForm());

      expect(state).toEqual({ message: "Invalid artwork status request." });
      expect(rpc).not.toHaveBeenCalled();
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
      expect(rpc).toHaveBeenCalledTimes(1);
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

  describe("recordPlacementArtworkVersion", () => {
    const versionResult = [{ artwork_package_id: "90000000-0000-4000-8000-000000000001", artwork_version_id: "91000000-0000-4000-8000-000000000001", version_number: 1, current_version_id: "91000000-0000-4000-8000-000000000001", placement_id: "80000000-0000-4000-8000-000000000001", artwork_status: "received", asset_count: 1 }];

    it.each(roleCases)("allows %s with matching version authorization parity", async (role, membershipId, placementAssignedMembershipId, opportunityAssignedMembershipId) => {
      const { rpc } = arrangeContext({ role, membershipId, placementAssignedMembershipId, opportunityAssignedMembershipId, rpcData: versionResult });

      await recordPlacementArtworkVersion({}, versionForm());

      expect(rpc).toHaveBeenCalledTimes(1);
    });

    it("passes exact asset JSON and normalized null notes/metadata to the version RPC", async () => {
      const { rpc } = arrangeContext({ rpcData: versionResult });
      const asset = { ...validAsset, metadata: null, sha256_checksum: null };

      await recordPlacementArtworkVersion({}, versionForm({ notes: undefined, assets: JSON.stringify([asset]) }));

      expect(rpc).toHaveBeenCalledWith("record_placement_artwork_version", {
        p_org_id: "20000000-0000-4000-8000-000000000001",
        p_placement_id: "80000000-0000-4000-8000-000000000001",
        p_submission_source: "staff_entered",
        p_notes: null,
        p_assets: [{ ...asset, metadata: {}, sha256_checksum: null }],
      });
    });

    it.each(["salesperson", "finance", "advertiser"])("denies %s before the version RPC", async (role) => {
      const { rpc } = arrangeContext({ role, membershipId: "30000000-0000-4000-8000-000000000099", placementAssignedMembershipId: "30000000-0000-4000-8000-000000000003", opportunityAssignedMembershipId: "30000000-0000-4000-8000-000000000004", rpcData: versionResult });

      const state = await recordPlacementArtworkVersion({}, versionForm());

      expect(state).toEqual({ message: "You are not authorized to perform that artwork transition." });
      expect(rpc).not.toHaveBeenCalled();
    });

    it("does not call the version RPC for invalid or duplicate assets", async () => {
      const { rpc } = arrangeContext({ rpcData: versionResult });
      const duplicate = JSON.stringify([validAsset, { ...validAsset, asset_role: "back" }]);

      const state = await recordPlacementArtworkVersion({}, versionForm({ assets: duplicate }));

      expect(state.message).toBe("Review the artwork version.");
      expect(rpc).not.toHaveBeenCalled();
    });

    it("returns exact safe indexed paths for nested asset validation issues", async () => {
      const { rpc } = arrangeContext({ rpcData: versionResult });
      const assets = [
        {
          ...validAsset,
          byte_size: 0,
          metadata: { width_px: 0 },
        },
        {
          ...validAsset,
          asset_role: "back",
          storage_object_path: "/folder//../back.png",
          original_filename: "",
          metadata: { page_count: 1.5 },
        },
      ];

      const state = await recordPlacementArtworkVersion(
        {},
        versionForm({ assets: JSON.stringify(assets) }),
      );

      expect(Object.keys(state.errors ?? {}).sort()).toEqual([
        "assets.0.byte_size",
        "assets.0.metadata.width_px",
        "assets.1.metadata.page_count",
        "assets.1.original_filename",
        "assets.1.storage_object_path",
      ]);
      expect(state.errors?.["assets.1.storage_object_path"]).toHaveLength(3);
      expect(state.formErrors).toBeUndefined();
      expect(rpc).not.toHaveBeenCalled();
    });

    it("keeps top-level paths accessible and never reflects an unknown submitted key", async () => {
      const { rpc } = arrangeContext({ rpcData: versionResult });
      const submittedKey = "attacker_secret_field";
      const state = await recordPlacementArtworkVersion(
        {},
        versionForm({
          placementId: "bad",
          submissionSource: "email",
          notes: "   ",
          assets: JSON.stringify([
            {
              ...validAsset,
              asset_role: "Front",
              storage_bucket: "Bad Bucket",
              mime_type: "image/gif",
              metadata: {
                width_px: 1200,
                [submittedKey]: "do-not-reflect",
              },
            },
          ]),
        }),
      );

      expect(Object.keys(state.errors ?? {}).sort()).toEqual([
        "assets.0.asset_role",
        "assets.0.metadata",
        "assets.0.mime_type",
        "assets.0.storage_bucket",
        "notes",
        "placementId",
        "submissionSource",
      ]);
      expect(JSON.stringify(state)).not.toContain(submittedKey);
      expect(JSON.stringify(state)).not.toContain("do-not-reflect");
      expect(JSON.stringify(state)).not.toContain("must match pattern");
      expect(JSON.stringify(state)).not.toContain("image/png");
      expect(rpc).not.toHaveBeenCalled();
    });

    it("does not record an artwork version, revalidate, or mutate directly when shared context denies an inactive profile", async () => {
      const redirectError = new Error("NEXT_REDIRECT");
      const rpc = vi.fn();
      const mutations = { insert: vi.fn(), update: vi.fn(), upsert: vi.fn(), delete: vi.fn() };
      mocks.context.mockRejectedValueOnce(redirectError);

      await expect(recordPlacementArtworkVersion({}, versionForm())).rejects.toBe(redirectError);

      expect(mocks.createClient).not.toHaveBeenCalled();
      expect(rpc).not.toHaveBeenCalled();
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
      expect(mutations.insert).not.toHaveBeenCalled();
      expect(mutations.update).not.toHaveBeenCalled();
      expect(mutations.upsert).not.toHaveBeenCalled();
      expect(mutations.delete).not.toHaveBeenCalled();
    });

    it("maps insufficient-assets version failures safely and does not revalidate", async () => {
      const { rpc } = arrangeContext({ rpcError: { message: "INSUFFICIENT_ARTWORK_ASSETS internal" }, rpcData: versionResult });
      const consoleError = vi.spyOn(console, "error").mockImplementation(() => undefined);

      const state = await recordPlacementArtworkVersion({}, versionForm());

      expect(state.message).toBe("Provide all required artwork assets before recording a version.");
      expect(rpc).toHaveBeenCalledTimes(1);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
      consoleError.mockRestore();
    });

    it("maps artwork version state conflicts to the exact safe refresh message", async () => {
      const { rpc } = arrangeContext({
        rpcError: {
          code: "55000",
          message:
            "ARTWORK_VERSION_STATE_CONFLICT package=secret version=secret",
        },
        rpcData: versionResult,
      });
      const consoleError = vi
        .spyOn(console, "error")
        .mockImplementation(() => undefined);

      const state = await recordPlacementArtworkVersion({}, versionForm());

      expect(state).toEqual({
        message:
          "Artwork version state changed. Refresh the workspace and try again.",
      });
      expect(JSON.stringify(state)).not.toContain("secret");
      expect(rpc).toHaveBeenCalledTimes(1);
      expect(mocks.revalidatePath).not.toHaveBeenCalled();
      consoleError.mockRestore();
    });

    it("revalidates only artwork and the affected campaign after version recording succeeds", async () => {
      arrangeContext({ rpcData: versionResult });

      await expect(recordPlacementArtworkVersion({}, versionForm())).resolves.toEqual({ success: true, message: "Artwork version recorded." });

      expect(mocks.revalidatePath.mock.calls).toEqual([["/artwork"], ["/campaigns/50000000-0000-4000-8000-000000000001"]]);
    });

    it("does not directly mutate version, asset, package, placement, or audit tables", async () => {
      const { mutations } = arrangeContext({ rpcData: versionResult });

      await recordPlacementArtworkVersion({}, versionForm());

      expect(mutations.insert).not.toHaveBeenCalled();
      expect(mutations.update).not.toHaveBeenCalled();
      expect(mutations.upsert).not.toHaveBeenCalled();
      expect(mutations.delete).not.toHaveBeenCalled();
    });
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
