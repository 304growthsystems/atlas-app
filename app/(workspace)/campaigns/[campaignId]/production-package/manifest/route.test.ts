import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  authenticate: vi.fn(),
  load: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/production-package-download", () => {
  class ProductionPackageDownloadError extends Error {
    constructor(public readonly code: string) { super("PRODUCTION_PACKAGE_DOWNLOAD_FAILED"); }
  }
  return {
    ProductionPackageDownloadError,
    isCanonicalCampaignUuid: (value: unknown) => typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u.test(value),
    isRedirectSignal: (error: unknown) => Boolean((error as { digest?: string })?.digest?.startsWith("NEXT_REDIRECT;")),
    requireProductionPackageRequestAuthentication: mocks.authenticate,
  };
});
vi.mock("@/lib/query", () => {
  class CampaignProductionPackageQueryError extends Error {
    constructor(public readonly code: string) { super("APPLICATION_QUERY_FAILED"); }
  }
  return { CampaignProductionPackageQueryError, loadCampaignProductionPackage: mocks.load };
});

import { canonicalJson, productionManifestDigest } from "@/lib/production-package";
import { CampaignProductionPackageQueryError } from "@/lib/query";
import { ProductionPackageDownloadError } from "@/lib/production-package-download";
import { GET } from "./route";

const campaignId = "a5000000-0000-4000-8000-000000000001";
function manifest() {
  return { schema: "atlas.production-manifest.v1", campaign: { name: "Atlas", territory: "North", product_type: "Postcard", publication_date: "2028-12-31", print_deadline: "2028-12-15", mailing_quantity: 5000, slot_count: 1 }, production: { finished_width: "9", finished_height: "12.25", dimension_unit: "in", bleed: "0.125", safe_margin: "0.25", printed_sides: 2, color_mode: "CMYK", minimum_resolution_dpi: 300, stock_substrate: "Gloss", finish_coating: "Aqueous", output_profile: null, preferred_print_method: null, proof_type: null, quantity_tolerance_percent: null, notes: null }, release: { released_at: "2028-12-10T15:30:00.000000Z" }, slots: [{ sequence: 1, label: "Front", section: "Front", advertiser_name: "Advertiser", artwork: [{ sequence: 1, role: "front", path: "artwork/slot-001-front/01-front.pdf", media_type: "application/pdf", bytes: 3, sha256: "a".repeat(64) }] }] };
}
function model(overrides: Record<string, unknown> = {}) {
  const value = manifest();
  return { campaignId, campaignStatus: "ready_for_print", package: { present: true, createdAt: "2028-12-10T16:00:00.000Z", createdAtDisplay: "Dec 10", manifestVersion: "atlas.production-manifest.v1", manifestSha256: productionManifestDigest(value), packageFingerprintSha256: "b".repeat(64), assetCount: 1, totalAssetBytes: "3", manifest: value, ...overrides } };
}
function request(id = campaignId) {
  return GET(new Request(`http://localhost/campaigns/${id}/production-package/manifest`), { params: Promise.resolve({ campaignId: id }) });
}

describe("production package manifest GET", () => {
  beforeEach(() => {
    mocks.authenticate.mockReset().mockResolvedValue(undefined);
    mocks.load.mockReset().mockResolvedValue(model());
  });

  it.each(["owner", "administrator", "designer"])("returns exact canonical bytes for authorized %s", async () => {
    const response = await request();
    const expected = canonicalJson(manifest());
    expect(response.status).toBe(200);
    expect(await response.text()).toBe(expected);
    expect(response.headers.get("content-length")).toBe(String(new TextEncoder().encode(expected).byteLength));
    expect(mocks.authenticate).toHaveBeenCalledTimes(1);
    expect(mocks.load).toHaveBeenCalledWith(campaignId);
  });

  it("sets immutable private attachment headers without internal identifiers", async () => {
    const response = await request();
    expect(response.headers.get("content-type")).toBe("application/json; charset=utf-8");
    expect(response.headers.get("content-disposition")).toBe("attachment; filename=\"manifest.json\"");
    expect(response.headers.get("cache-control")).toBe("private, no-store, max-age=0");
    expect(response.headers.get("x-content-type-options")).toBe("nosniff");
    expect([...response.headers].join(" ")).not.toMatch(/storage|package-id|release-id|organization/i);
  });

  it("rejects an invalid Campaign UUID before authentication", async () => {
    const response = await request("A5000000-0000-4000-8000-000000000001");
    expect(response.status).toBe(404);
    expect(mocks.authenticate).not.toHaveBeenCalled();
    expect(mocks.load).not.toHaveBeenCalled();
  });

  it("returns 401 for an unauthenticated request", async () => {
    mocks.authenticate.mockRejectedValue(new ProductionPackageDownloadError("AUTH_REQUIRED" as never));
    const response = await request();
    expect(response.status).toBe(401);
    expect(await response.text()).toBe("Authentication required.");
  });

  it.each(["CAMPAIGN_PRODUCTION_PACKAGE_NOT_AUTHORIZED", "CAMPAIGN_PRODUCTION_PACKAGE_TRUSTED_CONTEXT_INVALID"])(
    "returns 403 for %s",
    async (code) => {
      mocks.load.mockRejectedValue(new CampaignProductionPackageQueryError(code as never));
      const response = await request();
      expect(response.status).toBe(403);
      expect(await response.text()).toBe("You are not authorized to access this production package.");
    },
  );

  it.each(["CAMPAIGN_NOT_FOUND", "CAMPAIGN_PRODUCTION_PACKAGE_REQUIRED", "CAMPAIGN_PRODUCTION_PACKAGE_UNAVAILABLE"])(
    "returns a nondisclosing 404 for %s",
    async (code) => {
      mocks.load.mockRejectedValue(new CampaignProductionPackageQueryError(code as never));
      const response = await request();
      expect(response.status).toBe(404);
      expect(await response.text()).toBe("Production package is not available.");
    },
  );

  it("returns 404 for the strict no-package model", async () => {
    mocks.load.mockResolvedValue(model({ present: false, manifest: null, manifestSha256: null }));
    expect((await request()).status).toBe(404);
  });

  it("recomputes the digest and refuses corrupted manifest content", async () => {
    mocks.load.mockResolvedValue(model({ manifestSha256: "c".repeat(64) }));
    const response = await request();
    expect(response.status).toBe(409);
    expect(await response.text()).toBe("Production package integrity could not be verified.");
  });

  it("hides malformed models and raw dependency errors", async () => {
    mocks.load.mockResolvedValue({ package: null });
    let response = await request();
    expect(response.status).toBe(409);
    mocks.load.mockRejectedValue(new Error("private storage path and SQLSTATE 42501"));
    response = await request();
    expect(response.status).toBe(409);
    expect(await response.text()).not.toMatch(/storage|42501/i);
  });

  it("performs no mutation or audit operation on repeated GET", async () => {
    expect((await request()).status).toBe(200);
    expect((await request()).status).toBe(200);
    expect(mocks.load).toHaveBeenCalledTimes(2);
    expect(mocks.authenticate).toHaveBeenCalledTimes(2);
  });
});
