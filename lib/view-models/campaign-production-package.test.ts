import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

import {
  CampaignProductionPackageValidationError,
  buildCampaignProductionPackageViewModel,
  validateCampaignProductionPackageResult,
} from "./campaign-production-package";

const campaignId = "a3000000-0000-4000-8000-000000000001";
function manifest() {
  return {
    campaign: {
      name: "August Atlas",
      territory: "North",
      product_type: "Postcard",
      publication_date: "2028-12-31",
      print_deadline: "2028-12-15",
      mailing_quantity: 5000,
      slot_count: 1,
    },
    production: {
      finished_width: "9",
      finished_height: "12.25",
      dimension_unit: "in",
      bleed: "0.125",
      safe_margin: "0.25",
      printed_sides: 2,
      color_mode: "CMYK",
      minimum_resolution_dpi: 300,
      stock_substrate: "100 lb gloss cover",
      finish_coating: "Aqueous",
      output_profile: "GRACoL 2013",
      preferred_print_method: "Offset",
      proof_type: "Contract",
      quantity_tolerance_percent: "5",
      notes: null,
    },
    release: { released_at: "2028-12-10T15:30:00.000000Z" },
    slots: [{
      sequence: 1,
      label: "Front Panel",
      section: "Front",
      advertiser_name: "Safe Advertiser",
      artwork: [{
        sequence: 1,
        role: "front",
        path: "artwork/slot-001-front-panel/01-front.pdf",
        media_type: "application/pdf",
        bytes: 111,
      }],
    }],
  };
}

function row(overrides: Record<string, unknown> = {}) {
  const value = manifest();
  return {
    campaign_id: campaignId,
    campaign_status: "ready_for_print",
    package_present: true,
    created_at: "2028-12-10T16:00:00Z",
    manifest_version: "atlas.production-manifest.v1",
    package_contents_json: value,
    asset_count: 1,
    total_asset_bytes: "111",
    package_integrity_verified: true,
    submission_present: false,
    submitted_at: null,
    submission_method: null,
    printer_name: null,
    external_reference: null,
    submitted_by_display_name: null,
    ...overrides,
  };
}

function reject(value: unknown) {
  expect(() => validateCampaignProductionPackageResult(value, campaignId))
    .toThrow(CampaignProductionPackageValidationError);
}

describe("campaign production package view model", () => {
  it("validates the complete immutable manifest and builds only the safe model", () => {
    const model = buildCampaignProductionPackageViewModel(
      validateCampaignProductionPackageResult(row(), campaignId),
    );
    expect(model).toMatchObject({
      campaignId,
      campaignStatus: "ready_for_print",
      package: {
        present: true,
        createdAt: "2028-12-10T16:00:00.000Z",
        createdAtDisplay: "Dec 10, 2028, 4:00 PM UTC",
        assetCount: 1,
        totalAssetBytes: "111",
      },
    });
    expect(JSON.stringify(model)).not.toMatch(/organization_id|storage_|package_id|release_id|membership|sha256|fingerprint/i);
  });

  it("accepts the exact all-null no-package state without fabricating a manifest", () => {
    const absent = row({
      package_present: false,
      created_at: null,
      manifest_version: null,
      package_contents_json: null,
      asset_count: null,
      total_asset_bytes: null,
      package_integrity_verified: null,
    });
    expect(validateCampaignProductionPackageResult(absent, campaignId).package_contents_json).toBeNull();
  });

  it.each(["sent_to_printer", "mailed_or_published", "completed"])(
    "accepts eligible later status %s",
    (campaignStatus) => {
      expect(validateCampaignProductionPackageResult(
        row({
          campaign_status: campaignStatus,
          submission_present: true,
          submitted_at: "2028-12-10T17:00:00Z",
          submission_method: "printer_portal",
          printer_name: "Atlas Print",
          external_reference: "JOB-42",
          submitted_by_display_name: "Morgan Lee",
        }), campaignId,
      ).campaign_status).toBe(campaignStatus);
    },
  );

  it.each([null, "row", 1, [], [row()], [row(), row()]])(
    "rejects malformed top-level value %j",
    reject,
  );

  it("rejects missing, extra, accessor, symbol, and inherited fields", () => {
    const missing: Record<string, unknown> = row(); delete missing.created_at;
    const extra = { ...row(), storage_path: "secret" };
    const accessor = row(); Object.defineProperty(accessor, "asset_count", { enumerable: true, get: () => 1 });
    const symbol = row(); Object.defineProperty(symbol, Symbol("secret"), { enumerable: true, value: 1 });
    const inherited = Object.assign(Object.create({ organization_id: "secret" }), row());
    for (const value of [missing, extra, accessor, symbol, inherited]) reject(value);
  });

  it.each([
    ["foreign campaign", { campaign_id: "a3000000-0000-4000-8000-000000000002" }],
    ["bad status", { campaign_status: "printing" }],
    ["canceled status", { campaign_status: "canceled" }],
    ["bad boolean", { package_present: 1 }],
    ["bad timestamp", { created_at: "tomorrow" }],
    ["bad manifest version", { manifest_version: "v2" }],
    ["bad integrity", { package_integrity_verified: "true" }],
    ["negative count", { asset_count: -1 }],
    ["oversized count", { asset_count: 25_001 }],
    ["lossy bigint", { total_asset_bytes: Number.MAX_SAFE_INTEGER + 1 }],
    ["noncanonical bigint", { total_asset_bytes: "0111" }],
  ])("rejects malformed parent semantics: %s", (_label, override) => reject(row(override)));

  it.each([
    "campaign", "production", "release", "slots",
  ])("rejects a missing top-level manifest field: %s", (key) => {
    const value = manifest() as Record<string, unknown>;
    delete value[key];
    reject(row({ package_contents_json: value }));
  });

  it.each([
    "finished_width", "finished_height", "dimension_unit", "bleed", "safe_margin",
    "printed_sides", "color_mode", "minimum_resolution_dpi", "stock_substrate",
    "finish_coating", "output_profile", "preferred_print_method", "proof_type",
    "quantity_tolerance_percent", "notes",
  ])("requires production specification %s", (key) => {
    const value = manifest();
    delete (value.production as Record<string, unknown>)[key];
    reject(row({ package_contents_json: value }));
  });

  it("rejects noncanonical production values instead of normalizing persisted evidence", () => {
    const value = manifest(); value.production.finished_height = "12.250";
    reject(row({ package_contents_json: value }));
  });

  it("rejects slot count and sequential slot invariants", () => {
    const value = manifest(); value.campaign.slot_count = 2;
    reject(row({ package_contents_json: value }));
    const second = manifest(); second.slots[0].sequence = 2;
    reject(row({ package_contents_json: second }));
  });

  it("rejects sequential asset and exact E2 path violations", () => {
    const sequence = manifest(); sequence.slots[0].artwork[0].sequence = 2;
    reject(row({ package_contents_json: sequence }));
    const path = manifest(); path.slots[0].artwork[0].path = "../../storage/private.pdf";
    reject(row({ package_contents_json: path }));
  });

  it("rejects duplicate package paths across slots", () => {
    const value = manifest();
    value.campaign.slot_count = 2;
    value.slots.push({ ...structuredClone(value.slots[0]), sequence: 2 });
    value.slots[1].artwork[0].path = value.slots[0].artwork[0].path;
    reject(row({ package_contents_json: value, asset_count: 2, total_asset_bytes: "222" }));
  });

  it("rejects parent asset-count and bigint byte-total mismatches", () => {
    reject(row({ asset_count: 2 }));
    reject(row({ total_asset_bytes: "112" }));
  });

  it("accepts a safe immutable submission projection", () => {
    const model = buildCampaignProductionPackageViewModel(
      validateCampaignProductionPackageResult(row({
        campaign_status: "sent_to_printer",
        submission_present: true,
        submitted_at: "2028-12-10T17:00:00Z",
        submission_method: "secure_file_transfer",
        printer_name: "Atlas Print",
        external_reference: "JOB-42",
        submitted_by_display_name: "Morgan Lee",
      }), campaignId),
    );
    expect(model.submission).toMatchObject({
      present: true,
      method: "secure_file_transfer",
      printerName: "Atlas Print",
      externalReference: "JOB-42",
      submittedByDisplayName: "Morgan Lee",
    });
  });

  it("rejects contradictory package absence", () => {
    reject(row({ package_present: false }));
  });
});
