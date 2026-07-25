import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("@/app/actions", () => ({
  reserveArtworkAssetUpload: vi.fn(),
  finalizeArtworkAssetUpload: vi.fn(),
  abandonArtworkAssetUpload: vi.fn(),
}));
vi.mock("@/lib/supabase/browser", () => ({
  createClient: vi.fn(),
}));

import {
  ArtworkAssetUploadForm,
  artworkUploadStageMessage,
  orchestrateArtworkAssetUpload,
  retryArtworkAssetFinalization,
  uploadReservedArtworkFile,
  validateArtworkFile,
  type ArtworkUploadDependencies,
} from "./artwork-asset-upload-form";

const placementId = "80000000-0000-4000-8000-000000000001";
const intakeId = "81000000-0000-4000-8000-000000000001";
const bucket = "artwork-assets";
const objectPath =
  "organizations/20000000-0000-4000-8000-000000000001/artwork-intakes/"
  + intakeId;

function artworkFile(
  name = "front.png",
  type = "image/png",
  bytes = 2048,
) {
  return new File([new Uint8Array(bytes)], name, { type });
}

function dependencies(
  overrides: Partial<ArtworkUploadDependencies> = {},
): ArtworkUploadDependencies {
  return {
    reserve: vi.fn().mockResolvedValue({
      success: true,
      intakeId,
      bucket,
      objectPath,
    }),
    upload: vi.fn().mockResolvedValue({ error: null }),
    finalize: vi.fn().mockResolvedValue({
      success: true,
      message: "Artwork asset uploaded securely.",
    }),
    abandon: vi.fn().mockResolvedValue({
      success: true,
      message: "Upload reservation released.",
    }),
    ...overrides,
  };
}

describe("controlled artwork asset upload flow", () => {
  it("runs reserve, exact-path upload, then finalization without sending the file to reservation", async () => {
    const deps = dependencies();
    const file = artworkFile();
    const stages: string[] = [];

    const result = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front_panel", file },
      deps,
      (stage) => stages.push(stage),
    );

    expect(result).toEqual({
      stage: "complete",
      message: "Artwork asset uploaded securely.",
    });
    expect(stages).toEqual(["reserving", "uploading", "finalizing"]);
    expect(deps.reserve).toHaveBeenCalledWith({
      placementId,
      assetRole: "front_panel",
      originalFilename: "front.png",
      expectedMimeType: "image/png",
      expectedByteSize: 2048,
    });
    expect(vi.mocked(deps.reserve).mock.calls[0][0]).not.toHaveProperty("file");
    expect(deps.upload).toHaveBeenCalledWith(bucket, objectPath, file);
    expect(deps.finalize).toHaveBeenCalledWith({ intakeId });
  });

  it("uses the exact returned bucket/path and exact Storage upload options", async () => {
    const upload = vi.fn().mockResolvedValue({ error: null });
    const from = vi.fn(() => ({ upload }));
    const file = artworkFile("proof.pdf", "application/pdf", 32);

    await uploadReservedArtworkFile(
      "trusted-bucket",
      "trusted/object-path",
      file,
      { storage: { from } },
    );

    expect(from).toHaveBeenCalledWith("trusted-bucket");
    expect(upload).toHaveBeenCalledWith(
      "trusted/object-path",
      file,
      {
        contentType: "application/pdf",
        upsert: false,
      },
    );
  });

  it.each([
    ["no file", null, "Select one artwork file."],
    ["zero byte", artworkFile("empty.png", "image/png", 0), "empty"],
    ["SVG", artworkFile("vector.svg", "image/svg+xml", 12), "PNG, JPEG, WebP, or PDF"],
    ["unsupported MIME", artworkFile("notes.txt", "text/plain", 12), "PNG, JPEG, WebP, or PDF"],
  ])("rejects %s before reservation", (_label, file, expected) => {
    expect(validateArtworkFile(file)).toContain(expected);
  });

  it("rejects a file over 100 MiB before reservation", () => {
    const file = artworkFile();
    Object.defineProperty(file, "size", { value: 104857601 });

    expect(validateArtworkFile(file)).toContain("100 MiB or smaller");
  });

  it.each([-1, 1.5, Number.NaN, Number.POSITIVE_INFINITY])(
    "rejects manipulated non-file size %s before reservation",
    (size) => {
      const file = artworkFile();
      Object.defineProperty(file, "size", { value: size });

      expect(validateArtworkFile(file)).toContain("size is invalid");
    },
  );

  it("rejects a safe-integer-boundary file size as over the accepted maximum", () => {
    const file = artworkFile();
    Object.defineProperty(file, "size", { value: Number.MAX_SAFE_INTEGER });

    expect(validateArtworkFile(file)).toContain("100 MiB or smaller");
  });

  it("accepts the exact maximum and treats MIME as authoritative over extension", () => {
    const file = artworkFile("misleading.svg", "image/png", 1);
    Object.defineProperty(file, "size", { value: 104857600 });

    expect(validateArtworkFile(file)).toBeNull();
  });

  it("does not upload when reservation fails", async () => {
    const upload = vi.fn();
    const deps = dependencies({
      reserve: vi.fn().mockResolvedValue({
        message: "The secure upload could not be prepared. Please try again.",
      }),
      upload,
    });

    const result = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front", file: artworkFile() },
      deps,
      vi.fn(),
    );

    expect(result.stage).toBe("failed");
    expect(upload).not.toHaveBeenCalled();
    expect(deps.finalize).not.toHaveBeenCalled();
  });

  it("maps raw Storage failure safely and attempts abandonment", async () => {
    const abandon = vi.fn().mockResolvedValue({
      success: true,
      message: "Upload reservation released.",
    });
    const deps = dependencies({
      upload: vi.fn().mockResolvedValue({
        error: {
          statusCode: "403",
          message: `policy denied bucket=${bucket} path=${objectPath}`,
        },
      }),
      abandon,
    });

    const result = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front", file: artworkFile() },
      deps,
      vi.fn(),
    );

    expect(result).toEqual({
      stage: "failed",
      message: "Upload authorization failed.",
    });
    expect(abandon).toHaveBeenCalledWith({ intakeId });
    expect(JSON.stringify(result)).not.toContain(bucket);
    expect(JSON.stringify(result)).not.toContain(objectPath);
    expect(deps.finalize).not.toHaveBeenCalled();
  });

  it("retains only intake ID for retry and never uploads again", async () => {
    const upload = vi.fn().mockResolvedValue({ error: null });
    const finalize = vi
      .fn()
      .mockResolvedValueOnce({
        message: "Verification was interrupted. Retry verification.",
        retryable: true,
        mayAbandon: false,
      })
      .mockResolvedValueOnce({
        success: true,
        message: "Artwork asset uploaded securely.",
      });
    const deps = dependencies({ upload, finalize });

    const first = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front", file: artworkFile() },
      deps,
      vi.fn(),
    );
    expect(first).toEqual({
      stage: "finalize_failed",
      message: "Verification was interrupted. Retry verification.",
      intakeId,
    });

    const retried = await retryArtworkAssetFinalization(
      intakeId,
      deps,
    );

    expect(retried.stage).toBe("complete");
    expect(upload).toHaveBeenCalledTimes(1);
    expect(deps.reserve).toHaveBeenCalledTimes(1);
    expect(finalize).toHaveBeenCalledTimes(2);
    expect(finalize).toHaveBeenLastCalledWith({ intakeId });
  });

  it("retains only intake ID when the browser loses the finalization response", async () => {
    const upload = vi.fn().mockResolvedValue({ error: null });
    const finalize = vi.fn().mockRejectedValue(
      new TypeError("Server Action transport interrupted"),
    );
    const deps = dependencies({ upload, finalize });

    const result = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front", file: artworkFile() },
      deps,
      vi.fn(),
    );

    expect(result).toEqual({
      stage: "finalize_failed",
      message: "Verification was interrupted. Retry verification.",
      intakeId,
    });
    expect(upload).toHaveBeenCalledTimes(1);
    expect(deps.reserve).toHaveBeenCalledTimes(1);
    expect(deps.abandon).not.toHaveBeenCalled();
  });

  it("keeps retry available when the retry transport is interrupted", async () => {
    const deps = dependencies({
      finalize: vi.fn().mockRejectedValue(
        new TypeError("Server Action transport interrupted"),
      ),
    });

    await expect(
      retryArtworkAssetFinalization(intakeId, deps),
    ).resolves.toEqual({
      stage: "finalize_failed",
      message: "Verification was interrupted. Retry verification.",
      intakeId,
    });
    expect(deps.abandon).not.toHaveBeenCalled();
  });

  it("fails safely when the reservation response is interrupted", async () => {
    const upload = vi.fn();
    const deps = dependencies({
      reserve: vi.fn().mockRejectedValue(
        new TypeError("Server Action transport interrupted"),
      ),
      upload,
    });

    const result = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front", file: artworkFile() },
      deps,
      vi.fn(),
    );

    expect(result).toEqual({
      stage: "failed",
      message: "The secure upload could not be prepared. Please try again.",
    });
    expect(upload).not.toHaveBeenCalled();
    expect(deps.finalize).not.toHaveBeenCalled();
  });

  it("resets definitively failed finalization and attempts abandonment", async () => {
    const abandon = vi.fn().mockResolvedValue({
      success: true,
      message: "Upload reservation released.",
    });
    const deps = dependencies({
      finalize: vi.fn().mockResolvedValue({
        message: "The uploaded asset did not match the selected file.",
        retryable: false,
        mayAbandon: true,
      }),
      abandon,
    });

    const result = await orchestrateArtworkAssetUpload(
      { placementId, assetRole: "front", file: artworkFile() },
      deps,
      vi.fn(),
    );

    expect(result).toEqual({
      stage: "failed",
      message: "The uploaded asset did not match the selected file.",
    });
    expect(abandon).toHaveBeenCalledWith({ intakeId });
  });

  it("exposes exact live stage messages without claiming byte progress", () => {
    expect(artworkUploadStageMessage("reserving", null)).toBe(
      "Preparing secure upload...",
    );
    expect(artworkUploadStageMessage("uploading", null)).toBe(
      "Uploading artwork asset...",
    );
    expect(artworkUploadStageMessage("finalizing", null)).toBe(
      "Verifying uploaded asset...",
    );
    expect(artworkUploadStageMessage("complete", "Done")).toBe("Done");
  });
});

describe("artwork asset upload presentation", () => {
  function renderForms() {
    return renderToStaticMarkup(
      <div>
        <ArtworkAssetUploadForm
          placementId={placementId}
          campaignName="Spring Mailer"
          advertiserName="Atlas Dental"
          artworkStatus="Requested"
          requirementSummary="Print-ready front panel"
          requiredAssetCount={2}
        />
        <ArtworkAssetUploadForm
          placementId="80000000-0000-4000-8000-000000000002"
          campaignName="Summer Mailer"
          advertiserName="Northside Market"
          artworkStatus="Revision required"
        />
      </div>,
    );
  }

  it("renders one native non-SVG file input with exact accepted types per form", () => {
    const html = renderForms();

    expect(html.match(/type="file"/g)).toHaveLength(2);
    expect(html).toContain(
      'accept=".png,.jpg,.jpeg,.webp,.pdf,image/png,image/jpeg,image/webp,application/pdf"',
    );
    expect(html).not.toContain("image/svg+xml");
    expect(html).not.toContain(".svg");
  });

  it("has accessible names, labels, help, native controls, and unique presentation IDs", () => {
    const html = renderForms();
    const ids = [...html.matchAll(/ id="([^"]+)"/g)].map((match) => match[1]);

    expect(html).toContain("Upload artwork asset for Spring Mailer");
    expect(html).toContain("Asset role");
    expect(html).toContain("Artwork file");
    expect(html).toContain("up to 100 MiB");
    expect(html).toContain("<button");
    expect(new Set(ids).size).toBe(ids.length);
  });

  it("never renders placement, intake, bucket, or path identifiers or optimistic workflow changes", () => {
    const html = renderForms();

    expect(html).not.toContain(placementId);
    expect(html).not.toContain(intakeId);
    expect(html).not.toContain(bucket);
    expect(html).not.toContain(objectPath);
    expect(html).not.toContain("Version 1");
    expect(html).not.toContain("Current status: Received");
  });
});
