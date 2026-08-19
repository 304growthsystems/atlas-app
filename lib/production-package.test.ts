import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  rpc: vi.fn(),
  download: vi.fn(),
}));

vi.mock("server-only", () => ({}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/supabase/storage-admin", () => ({
  createStorageAdminClient: () => ({
    rpc: mocks.rpc,
    storage: { from: () => ({ download: mocks.download }) },
  }),
}));

import {
  ProductionPackageError,
  buildProductionManifest,
  canonicalJson,
  extensionForProductionMimeType,
  hashProductionSourceAssetsSequentially,
  normalizeProductionPackageSpecifications,
  prepareCampaignProductionPackage,
  productionManifestDigest,
  productionPackageFingerprint,
  productionPackagePath,
  productionSpecificationsFingerprint,
  safeProductionPathComponent,
  sha256Hex,
  type ProductionPackageSpecificationsInput,
} from "@/lib/production-package";

const baseSpecifications: ProductionPackageSpecificationsInput = {
  finishedWidth: "9",
  finishedHeight: "12.250",
  dimensionUnit: "in",
  bleed: "0.125",
  safeMargin: "0.250",
  printedSides: 2,
  colorMode: " CMYK ",
  minimumResolutionDpi: 300,
  stockSubstrate: " 100# Gloss Cover ",
  finishCoating: " Aqueous ",
  outputProfile: "",
  preferredPrintMethod: " Offset ",
  proofType: null,
  quantityTolerancePercent: "5.000",
  productionNotes: "  Keep grain direction consistent. ",
};

const source = {
  campaign: {
    campaign_id: "00000000-0000-0000-0000-000000000101",
    name: "Winter Mailer",
    territory: "North",
    product_type: "Postcard",
    publication_date: "2028-12-31",
    print_deadline: "2028-12-15",
    mailing_quantity: 5000,
    slot_count: 1,
    production_release_id: "00000000-0000-0000-0000-000000000102",
    released_at: "2028-12-10T15:30:00.000000Z",
  },
  slots: [{
    source_campaign_slot_id: "00000000-0000-0000-0000-000000000103",
    identifier: "Front / Main",
    side_or_section: "Front",
    slot_sequence: 1,
    advertiser_name: "Acme & Sons",
    assets: [{
      source_artwork_asset_id: "00000000-0000-0000-0000-000000000104",
      asset_role: "print_ready",
      mime_type: "application/pdf",
      byte_size: "3",
      storage_bucket: "artwork-assets",
      storage_object_path: "private/internal/source.pdf",
      storage_object_id: "00000000-0000-0000-0000-000000000105",
      storage_object_version: "storage-version-1",
      asset_sequence: 1,
    }],
  }],
};

function expectInvalid(input: Partial<ProductionPackageSpecificationsInput>) {
  expect(() => normalizeProductionPackageSpecifications({
    ...baseSpecifications,
    ...input,
  })).toThrowError("CAMPAIGN_PRODUCTION_PACKAGE_SPECIFICATIONS_INVALID");
}

function manifestProduction(
  specifications: ProductionPackageSpecificationsInput,
): Record<string, unknown> {
  const normalized = normalizeProductionPackageSpecifications(specifications);
  return {
    finished_width: normalized.finishedWidth,
    finished_height: normalized.finishedHeight,
    dimension_unit: normalized.dimensionUnit,
    bleed: normalized.bleed,
    safe_margin: normalized.safeMargin,
    printed_sides: normalized.printedSides,
    color_mode: normalized.colorMode,
    minimum_resolution_dpi: normalized.minimumResolutionDpi,
    stock_substrate: normalized.stockSubstrate,
    finish_coating: normalized.finishCoating,
    output_profile: normalized.outputProfile,
    preferred_print_method: normalized.preferredPrintMethod,
    proof_type: normalized.proofType,
    quantity_tolerance_percent: normalized.quantityTolerancePercent,
    notes: normalized.productionNotes,
  };
}

function manifestEvidence(specifications: ProductionPackageSpecificationsInput) {
  const normalized = normalizeProductionPackageSpecifications(specifications);
  const assets = [{
    sourceArtworkAssetId: source.slots[0].assets[0].source_artwork_asset_id,
    storageObjectId: source.slots[0].assets[0].storage_object_id,
    storageObjectVersion: "storage-version-1",
    slotSequence: 1,
    assetSequence: 1,
    packagePath: "artwork/slot-001-front-main/01-print-ready.pdf",
    mimeType: "application/pdf",
    byteSize: "3",
    sha256Checksum: sha256Hex("abc"),
    advertiserName: "Acme & Sons",
    assetRole: "print_ready",
  }];
  const manifest = buildProductionManifest(source, normalized, assets);
  const manifestDigest = productionManifestDigest(manifest);
  return {
    normalized,
    assets,
    manifest,
    manifestDigest,
    packageFingerprint: productionPackageFingerprint(manifestDigest, assets),
  };
}

describe("production specification canonicalization", () => {
  it("normalizes valid production instructions deterministically", () => {
    expect(normalizeProductionPackageSpecifications(baseSpecifications)).toEqual({
      finishedWidth: "9",
      finishedHeight: "12.25",
      dimensionUnit: "in",
      bleed: "0.125",
      safeMargin: "0.25",
      printedSides: 2,
      colorMode: "CMYK",
      minimumResolutionDpi: 300,
      stockSubstrate: "100# Gloss Cover",
      finishCoating: "Aqueous",
      outputProfile: null,
      preferredPrintMethod: "Offset",
      proofType: null,
      quantityTolerancePercent: "5",
      productionNotes: "Keep grain direction consistent.",
    });
  });

  it.each([
    ["1.000", "1"],
    ["12.010", "12.01"],
    ["0.100", "0.1"],
    ["999.999", "999.999"],
    ["1000", "1000"],
  ])("canonicalizes decimal %s as %s", (value, expected) => {
    expect(normalizeProductionPackageSpecifications({
      ...baseSpecifications,
      finishedWidth: value,
    }).finishedWidth).toBe(expected);
  });

  it.each(["1e2", "1E2", "+1", "-1", "1,000", " 9", "9 ", "09", ".5", "1.", "1.0000", "NaN", "Infinity"])(
    "rejects malformed decimal %s",
    (finishedWidth) => expectInvalid({ finishedWidth }),
  );

  it.each(["0", "0.000", "1000.001", "999999999999999999999"])(
    "rejects out-of-range width %s",
    (finishedWidth) => expectInvalid({ finishedWidth }),
  );

  it.each(["0", "0.000", "1000.001"])(
    "rejects out-of-range height %s",
    (finishedHeight) => expectInvalid({ finishedHeight }),
  );

  it.each(["0", "0.000", "100"])("accepts bounded bleed %s", (bleed) => {
    expect(normalizeProductionPackageSpecifications({
      ...baseSpecifications,
      bleed,
    }).bleed).toBe(bleed === "0.000" ? "0" : bleed);
  });

  it.each(["100.001", "-0.1", "0.0000"])("rejects invalid bleed %s", (bleed) => {
    expectInvalid({ bleed });
  });

  it.each([1, 16])("accepts printed-sides boundary %s", (printedSides) => {
    expect(normalizeProductionPackageSpecifications({
      ...baseSpecifications,
      printedSides,
    }).printedSides).toBe(printedSides);
  });

  it.each([0, 17, 1.5, Number.NaN])("rejects printed-sides value %s", (printedSides) => {
    expectInvalid({ printedSides });
  });

  it.each([72, 2400])("accepts DPI boundary %s", (minimumResolutionDpi) => {
    expect(normalizeProductionPackageSpecifications({
      ...baseSpecifications,
      minimumResolutionDpi,
    }).minimumResolutionDpi).toBe(minimumResolutionDpi);
  });

  it.each([71, 2401, 300.5])("rejects DPI value %s", (minimumResolutionDpi) => {
    expectInvalid({ minimumResolutionDpi });
  });

  it("canonicalizes every empty optional string to null", () => {
    const normalized = normalizeProductionPackageSpecifications({
      ...baseSpecifications,
      outputProfile: "  ",
      preferredPrintMethod: "",
      proofType: "\t",
      quantityTolerancePercent: " ",
      productionNotes: null,
    });
    expect(normalized.outputProfile).toBeNull();
    expect(normalized.preferredPrintMethod).toBeNull();
    expect(normalized.proofType).toBeNull();
    expect(normalized.quantityTolerancePercent).toBeNull();
    expect(normalized.productionNotes).toBeNull();
  });

  it.each(["-1", "100.001", "001", "5.0000"])(
    "rejects invalid quantity tolerance %s",
    (quantityTolerancePercent) => expectInvalid({ quantityTolerancePercent }),
  );

  it.each([
    { colorMode: "bad\nmode" },
    { stockSubstrate: "<strong>paper</strong>" },
    { finishCoating: "" },
    { outputProfile: "x".repeat(161) },
    { preferredPrintMethod: "x".repeat(101) },
    { proofType: "x".repeat(101) },
    { productionNotes: "x".repeat(1001) },
  ])("rejects unsafe or overlong text %#", (overrides) => expectInvalid(overrides));
});

describe("package path generation", () => {
  it("generates the exact canonical logical path", () => {
    expect(productionPackagePath(1, "Front Main", 1, "print_ready", "application/pdf"))
      .toBe("artwork/slot-001-front-main/01-print-ready.pdf");
  });

  it.each([
    ["ＦＲＯＮＴ", "front"],
    ["a/b\\c", "a-b-c"],
    ["../../escape", "escape"],
    [".. hidden", "hidden"],
    ["hello!!!world", "hello-world"],
    ["a---b", "a-b"],
    ["CON", "safe-con"],
    ["Lpt9", "safe-lpt9"],
  ])("sanitizes %s as %s", (value, expected) => {
    expect(safeProductionPathComponent(value, "fallback-001")).toBe(expected);
  });

  it("uses a sequence-derived fallback and bounds long components", () => {
    expect(safeProductionPathComponent("💌///", "slot-007")).toBe("slot-007");
    expect(safeProductionPathComponent("a".repeat(100), "fallback")).toHaveLength(60);
  });

  it.each([
    ["image/png", "png"],
    ["image/jpeg", "jpg"],
    ["image/webp", "webp"],
    ["image/svg+xml", "svg"],
    ["application/pdf", "pdf"],
  ])("maps MIME %s to %s", (mime, extension) => {
    expect(extensionForProductionMimeType(mime)).toBe(extension);
  });

  it("rejects unsupported MIME and keeps duplicate human names unique by sequence", () => {
    expect(() => extensionForProductionMimeType("text/plain")).toThrow();
    const first = productionPackagePath(1, "Same", 1, "same", "image/png");
    const second = productionPackagePath(2, "Same", 1, "same", "image/png");
    expect(first).not.toBe(second);
  });

  it("never leaks UUIDs, source paths, advertiser names, or original filenames", () => {
    const path = productionPackagePath(1, "Front", 1, "artwork", "image/png");
    expect(path).not.toMatch(/00000000|private|acme|original/iu);
  });
});

describe("canonical manifest and content digests", () => {
  it("canonicalizes object keys independent of insertion order", () => {
    expect(canonicalJson({ z: 1, a: { y: 2, x: 3 } }))
      .toBe(canonicalJson({ a: { x: 3, y: 2 }, z: 1 }));
    expect(canonicalJson({ z: 1, a: { y: 2, x: 3 } }))
      .toBe('{"a":{"x":3,"y":2},"z":1}');
  });

  it("matches fixed SHA-256 vectors", () => {
    expect(sha256Hex("")).toBe("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
    expect(sha256Hex("abc")).toBe("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  });

  it("builds a deterministic manifest with nulls, Unicode, and no sensitive fields", () => {
    const normalized = normalizeProductionPackageSpecifications(baseSpecifications);
    const assets = [{
      sourceArtworkAssetId: source.slots[0].assets[0].source_artwork_asset_id,
      storageObjectId: source.slots[0].assets[0].storage_object_id,
      storageObjectVersion: "storage-version-1",
      slotSequence: 1,
      assetSequence: 1,
      packagePath: "artwork/slot-001-front-main/01-print-ready.pdf",
      mimeType: "application/pdf",
      byteSize: "3",
      sha256Checksum: sha256Hex("abc"),
      advertiserName: "Acme & Sons",
      assetRole: "print_ready",
    }];
    const first = buildProductionManifest(source, normalized, assets);
    const second = buildProductionManifest(structuredClone(source), normalized, assets);
    expect(canonicalJson(first)).toBe(canonicalJson(second));
    expect((first.production as Record<string, unknown>).output_profile).toBeNull();
    const serialized = canonicalJson(first);
    expect(serialized).not.toContain("campaign_id");
    expect(serialized).not.toContain("storage_object");
    expect(serialized).not.toContain("operation");
    expect(serialized).not.toContain("private/internal");
    expect(productionManifestDigest(first)).toMatch(/^[0-9a-f]{64}$/u);
    expect(productionPackageFingerprint(productionManifestDigest(first), assets))
      .toMatch(/^[0-9a-f]{64}$/u);
  });

  it("persists the exact normalized production specification snapshot", () => {
    const evidence = manifestEvidence(baseSpecifications);
    expect(evidence.manifest.production).toEqual(manifestProduction(baseSpecifications));
  });

  it("represents every absent optional specification as null", () => {
    const evidence = manifestEvidence({
      ...baseSpecifications,
      outputProfile: undefined,
      preferredPrintMethod: "",
      proofType: null,
      quantityTolerancePercent: " ",
      productionNotes: undefined,
    });
    expect(evidence.manifest.production).toMatchObject({
      output_profile: null,
      preferred_print_method: null,
      proof_type: null,
      quantity_tolerance_percent: null,
      notes: null,
    });
  });

  it.each([
    ["finishedWidth", "finished_width", "10"],
    ["finishedHeight", "finished_height", "13"],
    ["dimensionUnit", "dimension_unit", "mm"],
    ["bleed", "bleed", "0.25"],
    ["safeMargin", "safe_margin", "0.5"],
    ["printedSides", "printed_sides", 1],
    ["colorMode", "color_mode", "RGB"],
    ["minimumResolutionDpi", "minimum_resolution_dpi", 600],
    ["stockSubstrate", "stock_substrate", "80# Uncoated Cover"],
    ["finishCoating", "finish_coating", "Matte varnish"],
    ["outputProfile", "output_profile", "GRACoL 2013"],
    ["preferredPrintMethod", "preferred_print_method", "Digital"],
    ["proofType", "proof_type", "Contract proof"],
    ["quantityTolerancePercent", "quantity_tolerance_percent", "7.5"],
    ["productionNotes", "notes", "Rotate stock grain 90 degrees."],
  ] as const)(
    "%s flows through the manifest digest and package fingerprint",
    (inputKey, manifestKey, changedValue) => {
      const baseline = manifestEvidence(baseSpecifications);
      const changed = manifestEvidence({
        ...baseSpecifications,
        [inputKey]: changedValue,
      });
      expect((changed.manifest.production as Record<string, unknown>)[manifestKey])
        .toBe(changed.normalized[inputKey]);
      expect(canonicalJson(changed.manifest)).not.toBe(canonicalJson(baseline.manifest));
      expect(changed.manifestDigest).not.toBe(baseline.manifestDigest);
      expect(changed.packageFingerprint).not.toBe(baseline.packageFingerprint);
    },
  );

  it("preserves ordered slot and asset arrays", () => {
    expect(canonicalJson({ slots: [{ sequence: 2 }, { sequence: 1 }] }))
      .toContain('[{"sequence":2},{"sequence":1}]');
  });

  it("makes request fingerprints deterministic and specification-sensitive", () => {
    const first = productionSpecificationsFingerprint("campaign", { width: "9", bleed: "0" });
    const reordered = productionSpecificationsFingerprint("campaign", { bleed: "0", width: "9" });
    const changed = productionSpecificationsFingerprint("campaign", { width: "10", bleed: "0" });
    expect(first).toBe(reordered);
    expect(first).not.toBe(changed);
  });
});

describe("Storage hashing", () => {
  it("streams exact bytes and retains source Storage identity/version", async () => {
    const assets = await hashProductionSourceAssetsSequentially(
      source,
      async () => new Blob(["abc"], { type: "application/pdf" }),
    );
    expect(assets).toHaveLength(1);
    expect(assets[0]).toMatchObject({
      sha256Checksum: sha256Hex("abc"),
      byteSize: "3",
      storageObjectId: source.slots[0].assets[0].storage_object_id,
      storageObjectVersion: "storage-version-1",
    });
  });

  it("processes assets sequentially instead of accumulating a campaign", async () => {
    const twoAssetSource = structuredClone(source);
    twoAssetSource.slots[0].assets.push({
      ...twoAssetSource.slots[0].assets[0],
      source_artwork_asset_id: "00000000-0000-0000-0000-000000000106",
      storage_object_id: "00000000-0000-0000-0000-000000000107",
      storage_object_path: "private/internal/second.pdf",
      asset_sequence: 2,
    });
    let active = 0;
    let maximumActive = 0;
    await hashProductionSourceAssetsSequentially(twoAssetSource, async () => {
      active += 1;
      maximumActive = Math.max(maximumActive, active);
      await Promise.resolve();
      active -= 1;
      return new Blob(["abc"], { type: "application/pdf" });
    });
    expect(maximumActive).toBe(1);
  });

  it.each([
    [new Blob([], { type: "application/pdf" }), "zero or short object"],
    [new Blob(["abcd"], { type: "application/pdf" }), "oversized object"],
    [new Blob(["abc"], { type: "image/png" }), "MIME mismatch"],
  ])("rejects %s (%s)", async (blob) => {
    await expect(hashProductionSourceAssetsSequentially(source, async () => blob))
      .rejects.toThrow("CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH");
  });

  it("rejects missing and failed downloads with only a safe token", async () => {
    await expect(hashProductionSourceAssetsSequentially(source, async () => {
      throw new Error("raw private path and provider error");
    })).rejects.toEqual(new ProductionPackageError(
      "CAMPAIGN_PRODUCTION_PACKAGE_STORAGE_EVIDENCE_MISMATCH",
    ));
  });
});

describe("trusted orchestration replay", () => {
  beforeEach(() => {
    mocks.getCurrentContext.mockReset();
    mocks.rpc.mockReset();
    mocks.download.mockReset();
    mocks.getCurrentContext.mockResolvedValue({
      organizationId: "00000000-0000-0000-0000-000000000201",
      user: { id: "00000000-0000-0000-0000-000000000202" },
    });
  });

  it("returns identical-specification replay without downloading Storage", async () => {
    const normalized = normalizeProductionPackageSpecifications(baseSpecifications);
    mocks.rpc.mockResolvedValue({
      error: null,
      data: [{
        replayed: true,
        production_package_id: "00000000-0000-0000-0000-000000000203",
        created_at: "2028-12-11T00:00:00.000Z",
        asset_count: 1,
        total_asset_bytes: "3",
        manifest_sha256_checksum: "a".repeat(64),
        package_fingerprint_sha256_checksum: "b".repeat(64),
        manifest_json: {
          production: {
            finished_width: normalized.finishedWidth,
            finished_height: normalized.finishedHeight,
            dimension_unit: normalized.dimensionUnit,
            bleed: normalized.bleed,
            safe_margin: normalized.safeMargin,
            printed_sides: normalized.printedSides,
            color_mode: normalized.colorMode,
            minimum_resolution_dpi: normalized.minimumResolutionDpi,
            stock_substrate: normalized.stockSubstrate,
            finish_coating: normalized.finishCoating,
            output_profile: normalized.outputProfile,
            preferred_print_method: normalized.preferredPrintMethod,
            proof_type: normalized.proofType,
            quantity_tolerance_percent: normalized.quantityTolerancePercent,
            notes: normalized.productionNotes,
          },
        },
        source_json: null,
      }],
    });
    const result = await prepareCampaignProductionPackage({
      campaignId: source.campaign.campaign_id,
      operationId: "00000000-0000-0000-0000-000000000204",
      specifications: baseSpecifications,
    });
    expect(result.replayed).toBe(true);
    expect(result.totalAssetBytes).toBe("3");
    expect(mocks.download).not.toHaveBeenCalled();
    expect(mocks.rpc).toHaveBeenCalledTimes(1);
  });

  it("revalidates current source evidence before same-state replay", async () => {
    const evidence = manifestEvidence(baseSpecifications);
    mocks.rpc
      .mockResolvedValueOnce({
        error: null,
        data: [{
          replayed: true,
          production_package_id: "00000000-0000-0000-0000-000000000203",
          created_at: "2028-12-11T00:00:00.000Z",
          asset_count: 1,
          total_asset_bytes: "3",
          manifest_sha256_checksum: evidence.manifestDigest,
          package_fingerprint_sha256_checksum: evidence.packageFingerprint,
          manifest_json: evidence.manifest,
          source_json: source,
        }],
      })
      .mockResolvedValueOnce({
        error: null,
        data: [{
          campaign_id: source.campaign.campaign_id,
          production_package_id: "00000000-0000-0000-0000-000000000203",
          created_at: "2028-12-11T00:00:00.000Z",
          asset_count: 1,
          total_asset_bytes: "3",
          manifest_sha256_checksum: evidence.manifestDigest,
          package_fingerprint_sha256_checksum: evidence.packageFingerprint,
          replayed: true,
        }],
      });
    mocks.download.mockResolvedValue({
      data: new Blob(["abc"], { type: "application/pdf" }),
      error: null,
    });

    const result = await prepareCampaignProductionPackage({
      campaignId: source.campaign.campaign_id,
      operationId: "00000000-0000-0000-0000-000000000204",
      specifications: baseSpecifications,
    });

    expect(result.replayed).toBe(true);
    expect(mocks.download).toHaveBeenCalledTimes(1);
    expect(mocks.rpc).toHaveBeenCalledTimes(2);
    expect(mocks.rpc.mock.calls[1][0]).toBe("finalize_campaign_production_package");
  });

  function mockSuccessfulReplay(
    specifications: ProductionPackageSpecificationsInput = baseSpecifications,
  ) {
    mocks.rpc.mockResolvedValue({
      error: null,
      data: [{
        replayed: true,
        production_package_id: "00000000-0000-0000-0000-000000000203",
        created_at: "2028-12-11T00:00:00.000Z",
        asset_count: 1,
        total_asset_bytes: "3",
        manifest_sha256_checksum: "a".repeat(64),
        package_fingerprint_sha256_checksum: "b".repeat(64),
        manifest_json: { production: manifestProduction(specifications) },
        source_json: null,
      }],
    });
  }

  it.each([
    ["outputProfile", "GRACoL 2013"],
    ["preferredPrintMethod", "Digital"],
    ["proofType", "Contract proof"],
    ["quantityTolerancePercent", "7.5"],
    ["productionNotes", "Rotate stock grain 90 degrees."],
  ] as const)(
    "rejects changed optional %s under the same successful operation",
    async (inputKey, changedValue) => {
      mockSuccessfulReplay();
      await expect(prepareCampaignProductionPackage({
        campaignId: source.campaign.campaign_id,
        operationId: "00000000-0000-0000-0000-000000000204",
        specifications: { ...baseSpecifications, [inputKey]: changedValue },
      })).rejects.toThrow("CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT");
      expect(mocks.download).not.toHaveBeenCalled();
      expect(mocks.rpc).toHaveBeenCalledTimes(1);
    },
  );

  it.each([
    ["finishedWidth", "10"],
    ["finishedHeight", "13"],
    ["dimensionUnit", "mm"],
    ["bleed", "0.25"],
    ["safeMargin", "0.5"],
    ["printedSides", 1],
    ["colorMode", "RGB"],
    ["minimumResolutionDpi", 600],
    ["stockSubstrate", "80# Uncoated Cover"],
    ["finishCoating", "Matte varnish"],
  ] as const)(
    "rejects changed required %s under the same successful operation",
    async (inputKey, changedValue) => {
      mockSuccessfulReplay();
      await expect(prepareCampaignProductionPackage({
        campaignId: source.campaign.campaign_id,
        operationId: "00000000-0000-0000-0000-000000000204",
        specifications: { ...baseSpecifications, [inputKey]: changedValue },
      })).rejects.toThrow("CAMPAIGN_PRODUCTION_PACKAGE_OPERATION_CONFLICT");
      expect(mocks.download).not.toHaveBeenCalled();
      expect(mocks.rpc).toHaveBeenCalledTimes(1);
    },
  );
});
