import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("@/app/actions", () => ({
  finalizeArtworkAssetUpload: vi.fn(),
  abandonArtworkAssetUpload: vi.fn(),
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: vi.fn() }),
}));

import {
  ArtworkAssetIntakeRecovery,
  artworkIntakeRecoveryPendingMessage,
  performArtworkIntakeRecoveryOperation,
  type ArtworkAssetIntakeRecoveryProps,
} from "./artwork-asset-intake-recovery";

const intakeId = "81000000-0000-4000-8000-000000000001";

function props(
  overrides: Partial<ArtworkAssetIntakeRecoveryProps> = {},
): ArtworkAssetIntakeRecoveryProps {
  return {
    intakeId,
    originalFilename: "front-panel.png",
    assetRoleLabel: "Front panel",
    expectedMimeType: "image/png",
    expectedByteSizeLabel: "1 MiB",
    createdAtLabel: "Jan 1, 2028, 10:00 AM",
    expiresAtLabel: "Jan 2, 2028, 10:00 AM",
    reservationState: "active_object_present",
    canRetryFinalize: true,
    canAbandon: true,
    ...overrides,
  };
}

function dependencies(overrides: Record<string, unknown> = {}) {
  return {
    finalize: vi.fn().mockResolvedValue({
      success: true,
      message: "Artwork asset uploaded securely.",
    }),
    abandon: vi.fn().mockResolvedValue({
      success: true,
      message:
        "Reservation abandoned. Private upload cleanup may occur later.",
    }),
    refresh: vi.fn(),
    ...overrides,
  };
}

describe("artwork asset intake recovery presentation", () => {
  it("shows active object-present recovery with retry and abandon controls", () => {
    const html = renderToStaticMarkup(
      <ArtworkAssetIntakeRecovery {...props()} />,
    );

    expect(html).toContain("front-panel.png");
    expect(html).toContain("Front panel");
    expect(html).toContain("image/png");
    expect(html).toContain("1 MiB");
    expect(html).toContain("Upload found — verification required");
    expect(html).toContain("Retry verification for front-panel.png");
    expect(html).toContain("Abandon reservation for front-panel.png");
  });

  it("shows object-missing guidance with abandon only", () => {
    const html = renderToStaticMarkup(
      <ArtworkAssetIntakeRecovery
        {...props({
          reservationState: "active_object_missing",
          canRetryFinalize: false,
        })}
      />,
    );

    expect(html).toContain("Upload was not completed");
    expect(html).toContain(
      "Abandon this reservation, then start a new upload.",
    );
    expect(html).not.toContain("Retry verification");
    expect(html).toContain("Abandon reservation");
  });

  it("shows safe revoked-authority guidance with abandon only", () => {
    const html = renderToStaticMarkup(
      <ArtworkAssetIntakeRecovery
        {...props({ canRetryFinalize: false })}
      />,
    );

    expect(html).toContain(
      "You can no longer verify this upload, but you may abandon the reservation.",
    );
    expect(html).not.toContain("Retry verification");
    expect(html).toContain("Abandon reservation");
    expect(html).not.toMatch(
      /\b(Designer|Salesperson|Finance|assignment|authorization)\b/i,
    );
    expect(html).not.toMatch(/\b(deleted|erased|removed from Storage)\b/i);
    expect(html).not.toContain(intakeId);
  });

  it("shows an expired reservation with abandon only and no deletion claim", () => {
    const html = renderToStaticMarkup(
      <ArtworkAssetIntakeRecovery
        {...props({
          reservationState: "expired",
          canRetryFinalize: false,
        })}
      />,
    );

    expect(html).toContain("Reservation expired");
    expect(html).not.toContain("Retry verification");
    expect(html).not.toMatch(/\b(deleted|erased|removed from Storage)\b/i);
  });

  it("uses unique presentation IDs across multiple recovery cards", () => {
    const html = renderToStaticMarkup(
      <div>
        <ArtworkAssetIntakeRecovery {...props()} />
        <ArtworkAssetIntakeRecovery
          {...props({
            intakeId: "81000000-0000-4000-8000-000000000002",
            originalFilename: "back-panel.pdf",
          })}
        />
      </div>,
    );
    const ids = [...html.matchAll(/ id="([^"]+)"/g)].map(
      (match) => match[1],
    );

    expect(ids.length).toBeGreaterThan(0);
    expect(new Set(ids).size).toBe(ids.length);
  });

  it("never renders intake, bucket, path, organization, or placement identifiers", () => {
    const html = renderToStaticMarkup(
      <ArtworkAssetIntakeRecovery {...props()} />,
    );

    expect(html).not.toContain(intakeId);
    expect(html).not.toContain("artwork-assets");
    expect(html).not.toContain("organizations/");
    expect(html).not.toContain("placement");
    expect(html).not.toContain("membership");
  });

  it("provides exact safe pending messages", () => {
    expect(artworkIntakeRecoveryPendingMessage("retry")).toBe(
      "Verifying uploaded asset...",
    );
    expect(artworkIntakeRecoveryPendingMessage("abandon")).toBe(
      "Abandoning reservation...",
    );
  });
});

describe("artwork asset intake recovery actions", () => {
  it("retries finalization once with intake ID only and refreshes on success", async () => {
    const deps = dependencies();
    const result = await performArtworkIntakeRecoveryOperation({
      action: "retry",
      intakeId,
      lock: { current: false },
      dependencies: deps,
    });

    expect(result).toEqual({
      started: true,
      action: "retry",
      message: "Artwork asset uploaded securely.",
      isError: false,
    });
    expect(deps.finalize).toHaveBeenCalledTimes(1);
    expect(deps.finalize).toHaveBeenCalledWith({ intakeId });
    expect(deps.abandon).not.toHaveBeenCalled();
    expect(deps.refresh).toHaveBeenCalledTimes(1);
  });

  it("recovers the lock after retry transport rejection and remains retryable", async () => {
    const lock = { current: false };
    const deps = dependencies({
      finalize: vi
        .fn()
        .mockRejectedValueOnce(new TypeError("transport interrupted"))
        .mockResolvedValueOnce({
          success: true,
          message: "Artwork asset uploaded securely.",
        }),
    });

    const first = await performArtworkIntakeRecoveryOperation({
      action: "retry",
      intakeId,
      lock,
      dependencies: deps,
    });
    const second = await performArtworkIntakeRecoveryOperation({
      action: "retry",
      intakeId,
      lock,
      dependencies: deps,
    });

    expect(first).toMatchObject({
      started: true,
      message: "Verification was interrupted. Retry verification.",
      isError: true,
    });
    expect(second).toMatchObject({ started: true, isError: false });
    expect(deps.finalize).toHaveBeenCalledTimes(2);
    expect(deps.refresh).toHaveBeenCalledTimes(1);
  });

  it("refreshes after definitive retry failure because state may have changed", async () => {
    const deps = dependencies({
      finalize: vi.fn().mockResolvedValue({
        message: "This upload reservation is no longer active. Start a new upload.",
        retryable: false,
        mayAbandon: true,
      }),
    });

    const result = await performArtworkIntakeRecoveryOperation({
      action: "retry",
      intakeId,
      lock: { current: false },
      dependencies: deps,
    });

    expect(result).toMatchObject({ started: true, isError: true });
    expect(deps.refresh).toHaveBeenCalledTimes(1);
  });

  it("abandons once with intake ID only, refreshes, and preserves logical cleanup wording", async () => {
    const deps = dependencies();
    const result = await performArtworkIntakeRecoveryOperation({
      action: "abandon",
      intakeId,
      lock: { current: false },
      dependencies: deps,
    });

    expect(deps.abandon).toHaveBeenCalledTimes(1);
    expect(deps.abandon).toHaveBeenCalledWith({ intakeId });
    expect(deps.finalize).not.toHaveBeenCalled();
    expect(deps.refresh).toHaveBeenCalledTimes(1);
    expect(result).toMatchObject({
      message:
        "Reservation abandoned. Private upload cleanup may occur later.",
      isError: false,
    });
    expect(JSON.stringify(result)).not.toMatch(/\b(deleted|erased)\b/i);
  });

  it("blocks rapid duplicate operations synchronously", async () => {
    let resolveFinalization:
      | ((value: {
          success: true;
          message: string;
        }) => void)
      | undefined;
    const finalize = vi.fn(
      () =>
        new Promise<{ success: true; message: string }>((resolve) => {
          resolveFinalization = resolve;
        }),
    );
    const deps = dependencies({ finalize });
    const lock = { current: false };

    const first = performArtworkIntakeRecoveryOperation({
      action: "retry",
      intakeId,
      lock,
      dependencies: deps,
    });
    const duplicate = await performArtworkIntakeRecoveryOperation({
      action: "retry",
      intakeId,
      lock,
      dependencies: deps,
    });

    expect(duplicate).toEqual({ started: false });
    expect(finalize).toHaveBeenCalledTimes(1);

    resolveFinalization?.({
      success: true,
      message: "Artwork asset uploaded securely.",
    });
    await first;
    expect(lock.current).toBe(false);
  });
});
