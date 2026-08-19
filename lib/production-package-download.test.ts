import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  rpc: vi.fn(),
  createStorageAdminClient: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/supabase/server", () => ({ createClient: vi.fn() }));
vi.mock("@/lib/supabase/storage-admin", () => ({
  createStorageAdminClient: mocks.createStorageAdminClient,
}));

import {
  loadVerifiedProductionPackageManifest,
  productionManifestDownloadProjection,
  ProductionPackageDownloadError,
} from "@/lib/production-package-download";

const organizationId = "a1000000-0000-4000-8000-000000000001";
const campaignId = "a2000000-0000-4000-8000-000000000001";
const userId = "a3000000-0000-4000-8000-000000000001";
const manifest = { schema: "atlas.production-manifest.v1", slots: [] };

function row(overrides: Record<string, unknown> = {}) {
  return {
    manifest_json: manifest,
    manifest_sha256_checksum: "a".repeat(64),
    ...overrides,
  };
}

describe("loadVerifiedProductionPackageManifest", () => {
  beforeEach(() => {
    vi.resetAllMocks();
    mocks.getCurrentContext.mockResolvedValue({
      organizationId,
      user: { id: userId },
    });
    mocks.createStorageAdminClient.mockReturnValue({ rpc: mocks.rpc });
    mocks.rpc.mockResolvedValue({ data: [row()], error: null });
  });

  it("uses the service-only exact manifest resolver and returns only manifest integrity data", async () => {
    await expect(loadVerifiedProductionPackageManifest(campaignId)).resolves.toEqual({
      manifest,
      manifestSha256: "a".repeat(64),
    });
    expect(mocks.rpc).toHaveBeenCalledWith(
      "resolve_campaign_production_package_manifest_access",
      {
        p_org_id: organizationId,
        p_campaign_id: campaignId,
        p_actor_user_id: userId,
      },
    );
  });

  it.each<[unknown]>([
    [[]],
    [[row(), row()]],
    [[{ ...row(), storage_path: "private/object" }]],
    [[row({ manifest_json: null })]],
    [[row({ manifest_sha256_checksum: "not-a-digest" })]],
  ])("rejects malformed resolver data without exposing it", async (data) => {
    mocks.rpc.mockResolvedValueOnce({ data, error: null });
    await expect(loadVerifiedProductionPackageManifest(campaignId)).rejects.toMatchObject({
      name: "ProductionPackageDownloadError",
      code: "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      message: "PRODUCTION_PACKAGE_DOWNLOAD_FAILED",
    });
  });

  it("preserves allowlisted database failures and redacts unknown dependency errors", async () => {
    mocks.rpc.mockResolvedValueOnce({
      data: null,
      error: { message: "CAMPAIGN_PRODUCTION_PACKAGE_STALE" },
    });
    await expect(loadVerifiedProductionPackageManifest(campaignId)).rejects.toEqual(
      new ProductionPackageDownloadError("CAMPAIGN_PRODUCTION_PACKAGE_STALE"),
    );

    mocks.rpc.mockResolvedValueOnce({
      data: null,
      error: { message: "SQLSTATE 42501 private/storage/path" },
    });
    await expect(loadVerifiedProductionPackageManifest(campaignId)).rejects.toMatchObject({
      code: "CAMPAIGN_PRODUCTION_PACKAGE_INVARIANT_FAILURE",
      message: "PRODUCTION_PACKAGE_DOWNLOAD_FAILED",
    });
  });
});

describe("productionManifestDownloadProjection", () => {
  function fullManifest() {
    return {
      schema: "atlas.production-manifest.v1",
      campaign: { name: "Atlas", territory: "North", product_type: "Postcard", publication_date: "2028-12-31", print_deadline: "2028-12-15", mailing_quantity: 5000, slot_count: 1 },
      production: { finished_width: "9", finished_height: "12.25", dimension_unit: "in", bleed: "0.125", safe_margin: "0.25", printed_sides: 2, color_mode: "CMYK", minimum_resolution_dpi: 300, stock_substrate: "Gloss", finish_coating: "Aqueous", output_profile: null, preferred_print_method: null, proof_type: null, quantity_tolerance_percent: null, notes: null },
      release: { released_at: "2028-12-10T15:30:00.000000Z" },
      slots: [{ sequence: 1, label: "Front", section: "Front", advertiser_name: "Advertiser", artwork: [{ sequence: 1, role: "front", path: "artwork/slot-001-front/01-front.pdf", media_type: "application/pdf", bytes: 3, sha256: "a".repeat(64) }] }],
    };
  }

  it("constructs an exact browser-download projection without asset hashes", () => {
    const projected = productionManifestDownloadProjection(fullManifest());
    expect(JSON.stringify(projected)).not.toContain("sha256");
    expect(projected).toMatchObject({
      schema: "atlas.production-manifest.v1",
      slots: [{ artwork: [{ path: "artwork/slot-001-front/01-front.pdf" }] }],
    });
  });

  it("rejects extra fields and malformed asset hashes before download", () => {
    expect(() => productionManifestDownloadProjection({
      ...fullManifest(),
      operation_id: "private",
    })).toThrow("PRODUCTION_PACKAGE_DOWNLOAD_FAILED");
    const malformed = fullManifest();
    malformed.slots[0].artwork[0].sha256 = "bad";
    expect(() => productionManifestDownloadProjection(malformed))
      .toThrow("PRODUCTION_PACKAGE_DOWNLOAD_FAILED");
  });
});
