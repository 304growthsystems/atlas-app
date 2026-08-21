import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type {
  ArtworkAssetViewModel,
  ArtworkPlacementViewModel,
  ArtworkStatusGroupViewModel,
  ArtworkVersionViewModel,
} from "@/lib/view-models/artwork";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  getArtworkWorkspace: vi.fn(),
  getArtworkAssetIntakeRecovery: vi.fn(),
  artworkReviewForm: vi.fn(),
  artworkPrintReadyForm: vi.fn(),
}));

vi.mock("@/components/application-shell/direct-mail-boundary", () => ({
  requireDirectMailAccess: vi.fn().mockResolvedValue(undefined),
}));

vi.mock("@/lib/auth", () => ({
  getCurrentContext: mocks.getCurrentContext,
}));
vi.mock("@/lib/query", () => ({
  getArtworkWorkspace: mocks.getArtworkWorkspace,
  getArtworkAssetIntakeRecovery: mocks.getArtworkAssetIntakeRecovery,
}));
vi.mock("@/components/artwork/request-artwork-form", () => ({
  RequestArtworkForm: () => (
    <form aria-label="Request artwork form">
      <button type="submit">Request artwork</button>
    </form>
  ),
}));
vi.mock("@/components/artwork/artwork-asset-upload-form", () => ({
  ArtworkAssetUploadForm: ({
    campaignName,
    artworkStatus,
  }: {
    campaignName: string;
    artworkStatus: string;
  }) => (
    <form aria-label={`Upload artwork asset for ${campaignName}`}>
      <p>{artworkStatus}</p>
      <button type="submit">Upload artwork asset</button>
    </form>
  ),
}));
vi.mock("@/components/artwork/artwork-intake-consumption-form", () => ({
  ArtworkIntakeConsumptionForm: ({
    campaignName,
    currentArtworkStatus,
    requiredAssetCount,
    uploadedIntakes,
  }: {
    campaignName: string;
    currentArtworkStatus: "requested" | "revision_required";
    requiredAssetCount: number;
    uploadedIntakes: Array<{
      originalFilename: string;
      assetRoleLabel: string;
      mimeType: string;
      byteSizeLabel: string;
      uploadedAtLabel: string;
    }>;
  }) => (
    <form
      aria-label={
        currentArtworkStatus === "requested"
          ? `Record received artwork version for ${campaignName}`
          : `Submit revised artwork version for ${campaignName}`
      }
    >
      <p>Select at least {requiredAssetCount} uploaded assets.</p>
      {uploadedIntakes.map((row) => (
        <article key={row.originalFilename}>
          {row.originalFilename} · {row.assetRoleLabel} · {row.mimeType} ·{" "}
          {row.byteSizeLabel} · {row.uploadedAtLabel}
        </article>
      ))}
      <button type="submit">Record artwork version</button>
    </form>
  ),
}));
vi.mock("@/components/artwork/artwork-asset-intake-recovery", () => ({
  ArtworkAssetIntakeRecovery: ({
    originalFilename,
    reservationState,
    canRetryFinalize,
    canAbandon,
  }: {
    originalFilename: string;
    reservationState: string;
    canRetryFinalize: boolean;
    canAbandon: boolean;
  }) => (
    <article aria-label={`Recovery for ${originalFilename}`}>
      <p>{originalFilename}</p>
      <p>{reservationState}</p>
      {!canRetryFinalize && canAbandon && (
        <p>
          You can no longer verify this upload, but you may abandon the
          reservation.
        </p>
      )}
      {canRetryFinalize && <button type="button">Retry verification</button>}
      {canAbandon && <button type="button">Abandon reservation</button>}
    </article>
  ),
}));
vi.mock("@/components/artwork/artwork-asset-access-controls", () => ({
  ArtworkAssetAccessControls: ({
    filename,
    mimeType,
  }: {
    filename: string;
    mimeType: string;
  }) => (
    <div role="group" aria-label={`Secure access for ${filename}`}>
      {[
        "image/png",
        "image/jpeg",
        "image/webp",
        "application/pdf",
      ].includes(mimeType) && (
        <button type="button">View {filename} securely</button>
      )}
      <button type="button">Download {filename} securely</button>
    </div>
  ),
}));
vi.mock("@/components/artwork/artwork-review-form", () => ({
  ArtworkReviewForm: (props: {
    placementId: string;
    expectedVersionId: string;
    canRequestRevision: boolean;
    canApprove: boolean;
    currentVersionLabel?: string;
  }) => {
    mocks.artworkReviewForm(props);
    return (
      <section aria-label="Mock artwork review">
        {props.canRequestRevision && <button type="button">Request revision</button>}
        {props.canApprove && <button type="button">Approve current version</button>}
        {props.currentVersionLabel && <p>{props.currentVersionLabel}</p>}
      </section>
    );
  },
}));
vi.mock("@/components/artwork/artwork-print-ready-form", () => ({
  ArtworkPrintReadyForm: (props: {
    placementId: string;
    expectedVersionId: string;
    canReleaseForPrint: boolean;
    currentVersionLabel?: string;
  }) => {
    mocks.artworkPrintReadyForm(props);
    return (
      <section aria-label="Mock print-ready release">
        <button type="button">Mark current version print ready</button>
        {props.currentVersionLabel && <p>{props.currentVersionLabel}</p>}
      </section>
    );
  },
}));
vi.mock("next/link", () => ({
  default: ({
    href,
    children,
  }: {
    href: string;
    children: React.ReactNode;
  }) => <a href={href}>{children}</a>,
}));

import ArtworkPage from "./page";

function placement(
  id: string,
  artworkStatus: ArtworkPlacementViewModel["artworkStatus"],
  artworkStatusLabel: string,
  actions: ArtworkPlacementViewModel["actions"],
): ArtworkPlacementViewModel {
  return {
    id,
    campaignId: "50000000-0000-4000-8000-000000000001",
    campaignName: `Campaign ${id}`,
    campaignDetail: "Ohio Valley",
    advertiserName: "Atlas Dental",
    advertiserDetail: "Dental",
    opportunityId: "70000000-0000-4000-8000-000000000001",
    slotLabel: "Slot 1",
    placementStatus: "reserved",
    isCanceled: false,
    artworkStatus,
    artworkStatusLabel,
    dueAtLabel: "No due date",
    isOverdue: false,
    requiredAssetCount: null,
    currentVersionNumber: null,
    mostRecentSubmissionLabel: "No submissions",
    assignee: "Parker Placement",
    package: null,
    canAccessArtworkAssets: false,
    canRequestCurrentArtworkRevision: false,
    canApproveCurrentArtwork: false,
    canReleaseCurrentArtworkForPrint: false,
    actions,
    warnings: [],
  };
}

function group(
  status: ArtworkStatusGroupViewModel["status"],
  placements: ArtworkPlacementViewModel[],
): ArtworkStatusGroupViewModel {
  return {
    status,
    label: String(status),
    placements,
  };
}

function artworkPackage() {
  return {
    id: "90000000-0000-4000-8000-000000000001",
    requirementSummary: "Print-ready front panel",
    requiredAssetCount: 1,
    requestedAt: "2028-01-01T00:00:00Z",
    requestedAtLabel: "Jan 1, 2028",
    dueAt: "2028-01-02T00:00:00Z",
    dueAtLabel: "Jan 2, 2028",
    requestedBy: "Olivia Owner",
    currentVersion: null,
    versions: [],
  };
}

function immutableAsset(
  index: number,
  overrides: Partial<ArtworkAssetViewModel> = {},
): ArtworkAssetViewModel {
  return {
    id: `82000000-0000-4000-8000-${String(index).padStart(12, "0")}`,
    assetRole: "front_panel",
    originalFilename: `asset-${index}.png`,
    mimeType: "image/png",
    byteSize: 2048,
    byteSizeLabel: "2 KiB",
    metadata: [["Width", "800"]],
    accessEligible: true,
    ...overrides,
  };
}

function immutableVersion(
  index: number,
  assets: ArtworkAssetViewModel[],
  isCurrent = false,
): ArtworkVersionViewModel {
  return {
    id: `83000000-0000-4000-8000-${String(index).padStart(12, "0")}`,
    versionNumber: index,
    submissionSource: "Staff entered",
    submittedAt: `2028-01-0${index}T10:00:00Z`,
    submittedAtLabel: `Jan ${index}, 2028`,
    submitter: "Devon Designer",
    notes: null,
    isCurrent,
    assets,
  };
}

function reviewPlacement(
  overrides: Partial<ArtworkPlacementViewModel> = {},
): ArtworkPlacementViewModel {
  const current = immutableVersion(2, [immutableAsset(2)], true);
  return {
    ...placement("reviewable", "received", "Received", []),
    package: {
      ...artworkPackage(),
      currentVersion: current,
      versions: [current],
    },
    canAccessArtworkAssets: true,
    canRequestCurrentArtworkRevision: true,
    canApproveCurrentArtwork: true,
    canReleaseCurrentArtworkForPrint: false,
    currentVersionNumber: 2,
    ...overrides,
  };
}

describe("artwork page action integrity", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.artworkReviewForm.mockClear();
    mocks.artworkPrintReadyForm.mockClear();
    mocks.getCurrentContext.mockResolvedValue({
      supabase: {},
      organizationId: "20000000-0000-4000-8000-000000000001",
      membership: { id: "member-1", role: "owner", status: "active" },
    });
    mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map());
  });

  it("highlights only a selected-organization Artwork placement opened from Command Center", async () => {
    const focusedId = "81000000-0000-4000-8000-000000000001";
    const focused = {
      ...placement(focusedId, "requested", "Requested", []),
      campaignName: "Focused Campaign",
    };
    const other = {
      ...placement(
      "81000000-0000-4000-8000-000000000002",
      "requested",
      "Requested",
      [],
      ),
      campaignName: "Other Campaign",
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [focused, other],
      groups: [group("requested", [focused, other])],
    });
    mocks.getCurrentContext.mockResolvedValueOnce({
      supabase: {
        rpc: vi.fn().mockResolvedValue({
          data: [{ placement_id: focusedId }],
          error: null,
        }),
      },
      organizationId: "20000000-0000-4000-8000-000000000001",
      membership: { id: "member-1", role: "owner", status: "active" },
    });

    const html = renderToStaticMarkup(await ArtworkPage({
      searchParams: Promise.resolve({ focus: `ccn1_${"e".repeat(64)}` }),
    }));
    expect(html.match(/Opened from Command Center/g)).toHaveLength(1);
    expect(html).toContain("Focused Campaign");
    expect(html.replace(/<[^>]+>/g, " ")).not.toContain(focusedId);
    expect(html).not.toContain("focused Artwork item is no longer available");
  });

  it("renders secure controls for current and historical immutable assets", async () => {
    const current = immutableVersion(2, [
      immutableAsset(2, { originalFilename: "current-logo.png" }),
    ], true);
    const historical = immutableVersion(1, [
      immutableAsset(1, { originalFilename: "historical-logo.jpg", mimeType: "image/jpeg" }),
    ]);
    const authorized = {
      ...placement("secure-history", "received", "Received", [
        { label: "Approve artwork", available: true },
      ]),
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current, historical],
      },
      canAccessArtworkAssets: true,
      currentVersionNumber: 2,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [authorized],
      groups: [group("received", [authorized])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("Current version");
    expect(html).toContain("current-logo.png");
    expect(html).toContain("historical-logo.jpg");
    expect(html).toContain("View current-logo.png securely");
    expect(html).toContain("Download current-logo.png securely");
    expect(html).toContain("View historical-logo.jpg securely");
    expect(html).toContain("Download historical-logo.jpg securely");
    expect(html).toContain("Width");
    expect(html).not.toContain("storage_bucket");
    expect(html).not.toContain("storage_object_path");
    expect(html).not.toContain("sha256");
  });

  it.each([
    ["Owner", true, true],
    ["Administrator", true, true],
    ["Sales Manager", true, false],
    ["Designer", true, false],
    ["placement-assigned Salesperson", true, false],
    ["opportunity-assigned Salesperson", true, false],
  ])("renders %s review controls as primary actions, outside history", async (_label, canRequestRevision, canApprove) => {
    const row = reviewPlacement({
      canRequestCurrentArtworkRevision: canRequestRevision,
      canApproveCurrentArtwork: canApprove,
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("received", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain('aria-label="Mock artwork review"');
    expect(html.indexOf('aria-label="Mock artwork review"')).toBeLessThan(
      html.indexOf("Inspect package and version history"),
    );
    expect(html).not.toContain("No artwork action available");
    expect(mocks.artworkReviewForm).toHaveBeenCalledTimes(1);
    expect(mocks.artworkReviewForm).toHaveBeenCalledWith({
      placementId: row.id,
      expectedVersionId: row.package?.currentVersion?.id,
      canRequestRevision,
      canApprove,
      currentVersionLabel: "Version 2",
    });
  });

  it.each([
    ["Finance", false, false],
    ["Advertiser", false, false],
    ["unassigned Salesperson", false, false],
    ["unrelated-opportunity Salesperson", false, false],
  ])("does not render review controls for %s", async (_label, canRequestRevision, canApprove) => {
    const row = reviewPlacement({
      canRequestCurrentArtworkRevision: canRequestRevision,
      canApproveCurrentArtwork: canApprove,
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("received", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain('aria-label="Mock artwork review"');
    expect(mocks.artworkReviewForm).not.toHaveBeenCalled();
  });

  it("renders one review component for the current version and none beside historical versions", async () => {
    const current = immutableVersion(2, [immutableAsset(2)], true);
    const historical = immutableVersion(1, [immutableAsset(1)], false);
    const row = reviewPlacement({
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current, historical],
      },
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("received", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html.match(/aria-label="Mock artwork review"/g)).toHaveLength(1);
    expect(html.slice(html.indexOf("Inspect package and version history"))).not.toContain(
      'aria-label="Mock artwork review"',
    );
    expect(mocks.artworkReviewForm).toHaveBeenCalledTimes(1);
  });

  it.each([
    ["Owner", true],
    ["Administrator", true],
    ["Designer", true],
  ])("renders %s print-ready release as a primary action, outside history", async (_label, canReleaseForPrint) => {
    const current = immutableVersion(2, [immutableAsset(2)], true);
    const historical = immutableVersion(1, [immutableAsset(1)], false);
    const row = reviewPlacement({
      artworkStatus: "approved",
      artworkStatusLabel: "Approved",
      canRequestCurrentArtworkRevision: false,
      canApproveCurrentArtwork: false,
      canReleaseCurrentArtworkForPrint: canReleaseForPrint,
      actions: [{ label: "Mark print ready", available: true }],
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current, historical],
      },
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("approved", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain('aria-label="Mock print-ready release"');
    expect(html.match(/aria-label="Mock print-ready release"/g)).toHaveLength(1);
    expect(html.indexOf('aria-label="Mock print-ready release"')).toBeLessThan(
      html.indexOf("Inspect package and version history"),
    );
    expect(html).not.toContain("No artwork action available");
    expect(html).toContain("Download asset-2.png securely");
    expect(html).not.toContain("Action available: Mark print ready");
    expect(mocks.artworkPrintReadyForm).toHaveBeenCalledTimes(1);
    expect(mocks.artworkPrintReadyForm).toHaveBeenCalledWith({
      placementId: row.id,
      expectedVersionId: current.id,
      canReleaseForPrint: true,
      currentVersionLabel: "Version 2",
    });
    expect(Object.keys(mocks.artworkPrintReadyForm.mock.calls[0][0]).sort()).toEqual([
      "canReleaseForPrint",
      "currentVersionLabel",
      "expectedVersionId",
      "placementId",
    ]);
    expect(mocks.artworkReviewForm).not.toHaveBeenCalled();
  });

  it.each([
    ["Sales Manager", { canReleaseCurrentArtworkForPrint: false }],
    ["placement-assigned Salesperson", { canReleaseCurrentArtworkForPrint: false }],
    ["opportunity-assigned Salesperson", { canReleaseCurrentArtworkForPrint: false }],
    ["Finance", { canReleaseCurrentArtworkForPrint: false }],
    ["Advertiser", { canReleaseCurrentArtworkForPrint: false }],
    ["canceled placement", { canReleaseCurrentArtworkForPrint: true, isCanceled: true, placementStatus: "canceled", warnings: ["This placement is canceled and shown for historical context."] }],
    ["not_requested", { artworkStatus: "not_requested", artworkStatusLabel: "Not requested", canReleaseCurrentArtworkForPrint: false, package: null }],
    ["requested", { artworkStatus: "requested", artworkStatusLabel: "Requested", canReleaseCurrentArtworkForPrint: false }],
    ["received", { artworkStatus: "received", artworkStatusLabel: "Received", canReleaseCurrentArtworkForPrint: false }],
    ["revision_required", { artworkStatus: "revision_required", artworkStatusLabel: "Revision required", canReleaseCurrentArtworkForPrint: false }],
    ["print_ready", { artworkStatus: "print_ready", artworkStatusLabel: "Print ready", canReleaseCurrentArtworkForPrint: false }],
    ["missing package", { canReleaseCurrentArtworkForPrint: true, package: null }],
    ["inconsistent pointer", { canReleaseCurrentArtworkForPrint: true, package: { ...artworkPackage(), currentVersion: { ...immutableVersion(3, [immutableAsset(3)], false), isCurrent: false }, versions: [immutableVersion(3, [immutableAsset(3)], false)] } }],
    ["integrity warning", { canReleaseCurrentArtworkForPrint: true, warnings: ["One or more artwork asset records could not be verified. Secure asset access is unavailable until the data is corrected."] }],
  ])("does not render print-ready release controls for %s", async (_label, overrides) => {
    const row = reviewPlacement({
      artworkStatus: "approved",
      artworkStatusLabel: "Approved",
      canRequestCurrentArtworkRevision: false,
      canApproveCurrentArtwork: false,
      actions: [{ label: "Mark print ready", available: true }],
      ...(overrides as Partial<ArtworkPlacementViewModel>),
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group(row.artworkStatus, [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain('aria-label="Mock print-ready release"');
    expect(mocks.artworkPrintReadyForm).not.toHaveBeenCalled();
  });

  it("does not render print-ready release controls beside historical versions", async () => {
    const current = immutableVersion(2, [immutableAsset(2)], true);
    const historical = immutableVersion(1, [immutableAsset(1)], false);
    const row = reviewPlacement({
      artworkStatus: "approved",
      artworkStatusLabel: "Approved",
      canRequestCurrentArtworkRevision: false,
      canApproveCurrentArtwork: false,
      canReleaseCurrentArtworkForPrint: true,
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current, historical],
      },
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("approved", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html.match(/aria-label="Mock print-ready release"/g)).toHaveLength(1);
    expect(html.slice(html.indexOf("Inspect package and version history"))).not.toContain(
      'aria-label="Mock print-ready release"',
    );
    expect(mocks.artworkPrintReadyForm).toHaveBeenCalledWith({
      placementId: row.id,
      expectedVersionId: current.id,
      canReleaseForPrint: true,
      currentVersionLabel: "Version 2",
    });
    expect(html).toContain("Historical");
  });

  it.each([
    ["canceled placement", { isCanceled: true, placementStatus: "canceled", warnings: ["This placement is canceled and shown for historical context."] }],
    ["revision_required", { artworkStatus: "revision_required", artworkStatusLabel: "Revision required" }],
    ["approved", { artworkStatus: "approved", artworkStatusLabel: "Approved" }],
    ["print_ready", { artworkStatus: "print_ready", artworkStatusLabel: "Print ready" }],
    ["requested", { artworkStatus: "requested", artworkStatusLabel: "Requested" }],
    ["missing package", { package: null }],
    ["null current pointer", { package: { ...artworkPackage(), currentVersion: null, versions: [] } }],
    ["inconsistent current pointer", { package: { ...artworkPackage(), currentVersion: { ...immutableVersion(3, [immutableAsset(3)], false), isCurrent: false }, versions: [immutableVersion(3, [immutableAsset(3)], false)] } }],
    ["integrity warning", { warnings: ["One or more artwork asset records could not be verified. Secure asset access is unavailable until the data is corrected."] }],
  ])("does not render review controls for %s", async (_label, overrides) => {
    const row = reviewPlacement(overrides as Partial<ArtworkPlacementViewModel>);
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group(row.artworkStatus, [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain('aria-label="Mock artwork review"');
    expect(mocks.artworkReviewForm).not.toHaveBeenCalled();
  });

  it("keeps secure asset controls available when review controls are denied", async () => {
    const row = reviewPlacement({
      canRequestCurrentArtworkRevision: false,
      canApproveCurrentArtwork: false,
      canAccessArtworkAssets: true,
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("received", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("View asset-2.png securely");
    expect(html).toContain("Download asset-2.png securely");
    expect(html).not.toContain('aria-label="Mock artwork review"');
  });

  it("communicates revision-required and print-ready states without exposing workflow mutations", async () => {
    const revisionRequired = reviewPlacement({
      artworkStatus: "revision_required",
      artworkStatusLabel: "Revision required",
      canRequestCurrentArtworkRevision: false,
      canApproveCurrentArtwork: false,
    });
    const printReady = reviewPlacement({
      artworkStatus: "print_ready",
      artworkStatusLabel: "Print ready",
      canRequestCurrentArtworkRevision: false,
      canApproveCurrentArtwork: false,
      canReleaseCurrentArtworkForPrint: false,
    });
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [revisionRequired, printReady],
      groups: [
        group("revision_required", [revisionRequired]),
        group("print_ready", [printReady]),
      ],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("Revised artwork is required before review can continue.");
    expect(html).toContain("Artwork is print ready.");
    expect(html).not.toContain('aria-label="Mock artwork review"');
    expect(html).not.toContain('aria-label="Mock print-ready release"');
  });

  it("keeps canceled placement history read-only while preserving secure asset access", async () => {
    const current = immutableVersion(1, [
      immutableAsset(1, { originalFilename: "canceled-proof.pdf", mimeType: "application/pdf" }),
    ], true);
    const canceled = {
      ...placement("canceled-secure", "approved", "Approved", []),
      isCanceled: true,
      placementStatus: "canceled",
      warnings: ["This placement is canceled and shown for historical context."],
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current],
      },
      canAccessArtworkAssets: true,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [canceled],
      groups: [group("approved", [canceled])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("Canceled");
    expect(html).toContain("View canceled-proof.pdf securely");
    expect(html).toContain("Download canceled-proof.pdf securely");
    expect(html).not.toContain("Action available: Mark print ready");
    expect(html).not.toContain('aria-label="Upload artwork asset');
    expect(html).not.toContain('aria-label="Record received artwork version');
  });

  it.each([
    ["image/png", "safe.png", true],
    ["image/jpeg", "safe.jpg", true],
    ["image/webp", "safe.webp", true],
    ["application/pdf", "safe.pdf", true],
    ["image/svg+xml", "vector.svg", false],
  ] as const)("renders accepted %s access controls with correct inline behavior", async (mimeType, filename, hasView) => {
    const current = immutableVersion(1, [
      immutableAsset(1, { originalFilename: filename, mimeType }),
    ], true);
    const authorized = {
      ...placement(`mime-${mimeType}`, "received", "Received", []),
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current],
      },
      canAccessArtworkAssets: true,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [authorized],
      groups: [group("received", [authorized])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain(`Download ${filename} securely`);
    expect(html.includes(`View ${filename} securely`)).toBe(hasView);
  });

  it("fails closed for an unsupported asset presentation", async () => {
    const invalid = immutableVersion(1, [
      immutableAsset(1, {
        id: null,
        originalFilename: "unsafe.txt",
        mimeType: "text/plain",
        accessEligible: false,
      }),
    ], true);
    const warned = {
      ...placement("unsafe-asset", "received", "Received", []),
      package: {
        ...artworkPackage(),
        currentVersion: invalid,
        versions: [invalid],
      },
      canAccessArtworkAssets: false,
      warnings: [
        "One or more artwork asset records could not be verified. Secure asset access is unavailable until the data is corrected.",
      ],
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [warned],
      groups: [group("received", [warned])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("unsafe.txt");
    expect(html).toContain("could not be verified");
    expect(html).not.toContain("View unsafe.txt securely");
    expect(html).not.toContain("Download unsafe.txt securely");
  });

  it.each([
    "Finance",
    "Advertiser",
    "unassigned Salesperson",
  ])("renders no secure controls for %s read-model denial", async () => {
    const current = immutableVersion(1, [immutableAsset(1)], true);
    const denied = {
      ...placement("denied-history", "received", "Received", []),
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current],
      },
      canAccessArtworkAssets: false,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [denied],
      groups: [group("received", [denied])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("asset-1.png");
    expect(html).not.toContain("View asset-1.png securely");
    expect(html).not.toContain("Download asset-1.png securely");
  });

  it("renders secure controls for an assigned Salesperson read model", async () => {
    const current = immutableVersion(1, [immutableAsset(1)], true);
    const assigned = {
      ...placement("assigned-sales", "received", "Received", []),
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current],
      },
      canAccessArtworkAssets: true,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [assigned],
      groups: [group("received", [assigned])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("View asset-1.png securely");
    expect(html).toContain("Download asset-1.png securely");
  });

  it.each([
    ["missing package", null, []],
    ["duplicate/inconsistent package", artworkPackage(), ["Multiple artwork packages exist."]],
    ["invalid lineage", artworkPackage(), ["Current artwork version pointer references another package."]],
  ])("hides secure controls for %s", async (_label, packageModel, warnings) => {
    const current = immutableVersion(1, [immutableAsset(1)], true);
    const blocked = {
      ...placement("blocked-history", "received", "Received", []),
      package: packageModel
        ? {
            ...packageModel,
            currentVersion: current,
            versions: [current],
          }
        : null,
      canAccessArtworkAssets: false,
      warnings,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [blocked],
      groups: [group("received", [blocked])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain("View asset-1.png securely");
    expect(html).not.toContain("Download asset-1.png securely");
  });

  it.each([
    ["received", "Received"],
    ["approved", "Approved"],
    ["print_ready", "Print ready"],
    ["revision_required", "Revision required"],
  ] as const)("keeps secure history access visible in %s without enabling new workflow mutations", async (status, label) => {
    const current = immutableVersion(1, [immutableAsset(1)], true);
    const row = {
      ...placement(`state-${status}`, status, label, []),
      package: {
        ...artworkPackage(),
        currentVersion: current,
        versions: [current],
      },
      canAccessArtworkAssets: true,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group(status, [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("Download asset-1.png securely");
    expect(html).not.toContain("Approve artwork");
    expect(html).not.toContain("Request revision");
    expect(html).not.toContain("Mark print ready");
  });

  it("keeps the accepted B5B1 request form operational", async () => {
    const requestable = placement(
      "requestable",
      "not_requested",
      "Not requested",
      [{ label: "Request artwork", available: true }],
    );
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [requestable],
      groups: [group("not_requested", [requestable])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain('aria-label="Request artwork form"');
    expect(html).toContain("<button");
    expect(html).toContain("Request artwork");
  });

  it("renders recording, revision, and approval actions as disabled read-only controls", async () => {
    const requested = placement("requested", "requested", "Requested", [
      { label: "Record received version", available: true },
    ]);
    const revision = placement(
      "revision",
      "revision_required",
      "Revision required",
      [{ label: "Submit revised version", available: true }],
    );
    const received = placement("received", "received", "Received", [
      { label: "Request revision", available: true },
      { label: "Approve artwork", available: true },
    ]);
    const approved = placement("approved", "approved", "Approved", [
      { label: "Mark print ready", available: true },
    ]);
    const placements = [requested, revision, received, approved];
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements,
      groups: [
        group("requested", [requested]),
        group("revision_required", [revision]),
        group("received", [received]),
        group("approved", [approved]),
      ],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain("<form");
    for (const label of [
      "Record received version",
      "Submit revised version",
      "Request revision",
      "Approve artwork",
    ]) {
      expect(html).toContain(`Action available: ${label}`);
    }
    expect(html).not.toContain("Action available: Mark print ready");
    expect(html.match(/disabled=""/g)).toHaveLength(4);
    expect(html.match(/Read-only workspace/g)).toHaveLength(4);
  });

  it.each([
    ["requested", "Requested", "Record received version"],
    ["revision_required", "Revision required", "Submit revised version"],
  ] as const)("renders the controlled upload form for authorized %s artwork", async (status, label, actionLabel) => {
    const uploadable = {
      ...placement("uploadable", status, label, [
        { label: actionLabel, available: true },
      ]),
      package: artworkPackage(),
      requiredAssetCount: 1,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [uploadable],
      groups: [group(status, [uploadable])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain(
      `aria-label="Upload artwork asset for Campaign uploadable"`,
    );
    expect(html).toContain("Upload artwork asset");
    expect(html).toContain(`Action available: ${actionLabel}`);
    expect(html).toContain("Version workflow remains read-only");
    expect(html).not.toContain("Record artwork version");
  });

  it.each([
    ["unauthorized", []],
    ["missing conceptual action", [{ label: "Request revision", available: true }]],
  ])("does not render upload control for %s requested placement", async (_label, actions) => {
    const row = {
      ...placement("blocked", "requested", "Requested", actions),
      package: artworkPackage(),
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [row],
      groups: [group("requested", [row])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain('aria-label="Upload artwork asset');
  });

  it("does not render upload control for canceled or inconsistent placements", async () => {
    const canceled = {
      ...placement("canceled", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      isCanceled: true,
      package: artworkPackage(),
    };
    const inconsistent = {
      ...placement("inconsistent", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      package: artworkPackage(),
      warnings: ["Artwork package state is inconsistent."],
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [canceled, inconsistent],
      groups: [group("requested", [canceled, inconsistent])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain('aria-label="Upload artwork asset');
  });

  it.each([
    ["requested", "Requested", "Record received version"],
    ["revision_required", "Revision required", "Submit revised version"],
  ] as const)("renders the working consumption form with uploaded assets for authorized %s artwork", async (status, label, actionLabel) => {
    const uploadable = {
      ...placement("uploaded-safe", status, label, [
        { label: actionLabel, available: true },
      ]),
      package: artworkPackage(),
      requiredAssetCount: 1,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [uploadable],
      groups: [group(status, [uploadable])],
    });
    mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map([[
      "uploaded-safe",
      [recoveryRow({
        status: "uploaded",
        reservationState: null,
        uploadedAtLabel: "Jan 1, 2028, 10:05 AM",
        canRetryFinalize: false,
        canAbandon: false,
      })],
    ]]));

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain(
      status === "requested"
        ? "Record received artwork version for Campaign uploaded-safe"
        : "Submit revised artwork version for Campaign uploaded-safe",
    );
    expect(html).toContain("final-front.png");
    expect(html).toContain("Front panel");
    expect(html).toContain("image/png");
    expect(html).toContain("2 MiB");
    expect(html).toContain("Jan 1, 2028, 10:05 AM");
    expect(html).toContain("Select at least 1 uploaded assets.");
    expect(html).toContain('aria-label="Upload artwork asset');
    expect(html).not.toContain(`Action available: ${actionLabel}`);
    expect(html).not.toContain("81000000-0000-4000-8000-000000000001");
    expect(html).not.toContain("artwork-assets");
    expect(html).not.toContain("organizations/");
  });

  it("keeps consumption unavailable when no finalized uploaded intake exists", async () => {
    const requested = {
      ...placement("no-uploaded-intake", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      package: artworkPackage(),
      requiredAssetCount: 1,
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [requested],
      groups: [group("requested", [requested])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain('aria-label="Upload artwork asset');
    expect(html).not.toContain(
      'aria-label="Record received artwork version',
    );
    expect(html).toContain("Action available: Record received version");
  });

  it.each([
    ["unauthorized", "requested", false, [], []],
    ["canceled", "requested", true, [{ label: "Record received version", available: true }], []],
    ["inconsistent", "requested", false, [{ label: "Record received version", available: true }], ["Package integrity warning"]],
    ["not requested", "not_requested", false, [{ label: "Request artwork", available: true }], []],
    ["received", "received", false, [{ label: "Request revision", available: true }], []],
    ["approved", "approved", false, [{ label: "Mark print ready", available: true }], []],
    ["print ready", "print_ready", false, [], []],
  ] as const)(
    "does not add consumption to %s placement even when an uploaded row is present",
    async (_label, status, isCanceled, actions, warnings) => {
      const blocked = {
        ...placement(
          "blocked-consumption",
          status,
          status.replaceAll("_", " "),
          [...actions],
        ),
        isCanceled,
        package: status === "not_requested" ? null : artworkPackage(),
        warnings: [...warnings],
      };
      mocks.getArtworkWorkspace.mockResolvedValue({
        placements: [blocked],
        groups: [group(status, [blocked])],
      });
      mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map([[
        "blocked-consumption",
        [recoveryRow({
          placementId: "blocked-consumption",
          status: "uploaded",
          reservationState: null,
          uploadedAtLabel: "Jan 1, 2028, 10:05 AM",
          canRetryFinalize: false,
          canAbandon: false,
        })],
      ]]));

      const html = renderToStaticMarkup(await ArtworkPage());

      expect(html).not.toContain(
        'aria-label="Record received artwork version',
      );
      expect(html).not.toContain(
        'aria-label="Submit revised artwork version',
      );
    },
  );

  it("renders the creator recovery row separately from the working upload form", async () => {
    const uploadable = {
      ...placement("creator-recovery", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      package: artworkPackage(),
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [uploadable],
      groups: [group("requested", [uploadable])],
    });
    mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map([[
      "creator-recovery",
      [recoveryRow()],
    ]]));

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("Recovery for final-front.png");
    expect(html).toContain("Retry verification");
    expect(html).toContain("Abandon reservation");
    expect(html).toContain('aria-label="Upload artwork asset');
    expect(html).not.toContain("Record artwork version");
  });

  it("does not render another creator reservation when the secure query returns no row", async () => {
    const uploadable = {
      ...placement("other-creator", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      package: artworkPackage(),
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [uploadable],
      groups: [group("requested", [uploadable])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain("Artwork asset intake");
    expect(html).not.toContain("Recovery for");
  });

  it("renders role-revoked creator cleanup without upload or retry controls", async () => {
    const revokedCreator = {
      ...placement("revoked-creator", "requested", "Requested", []),
      package: artworkPackage(),
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [revokedCreator],
      groups: [group("requested", [revokedCreator])],
    });
    mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map([[
      "revoked-creator",
      [recoveryRow({
        placementId: "revoked-creator",
        canRetryFinalize: false,
      })],
    ]]));

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).toContain("Recovery for final-front.png");
    expect(html).not.toContain('aria-label="Upload artwork asset');
    expect(html).not.toContain("Retry verification");
    expect(html).toContain("Abandon reservation");
    expect(html).toContain(
      "You can no longer verify this upload, but you may abandon the reservation.",
    );
    expect(html).not.toContain("81000000-0000-4000-8000-000000000001");
    expect(html).not.toContain("artwork-assets");
    expect(html).not.toContain("organizations/");
  });

  it("keeps unauthorized uploaded rows suppressed when the secure query returns no row", async () => {
    const unauthorized = {
      ...placement("unauthorized-uploaded", "requested", "Requested", []),
      package: artworkPackage(),
    };
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements: [unauthorized],
      groups: [group("requested", [unauthorized])],
    });

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html).not.toContain("Uploaded assets");
    expect(html).not.toContain("Uploaded â€” awaiting version");
    expect(html).not.toContain('aria-label="Upload artwork asset');
  });

  it("keeps creator cleanup visible when placement state removes the conceptual upload action", async () => {
    const notRequested = placement(
      "not-requested-recovery",
      "not_requested",
      "Not requested",
      [{ label: "Request artwork", available: true }],
    );
    const canceled = {
      ...placement("canceled-recovery", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      isCanceled: true,
      package: artworkPackage(),
    };
    const inconsistent = {
      ...placement("inconsistent-recovery", "requested", "Requested", [
        { label: "Record received version", available: true },
      ]),
      package: artworkPackage(),
      warnings: ["Artwork package state is inconsistent."],
    };
    const unauthorized = {
      ...placement("unauthorized-recovery", "requested", "Requested", []),
      package: artworkPackage(),
    };
    const placements = [notRequested, canceled, inconsistent, unauthorized];
    mocks.getArtworkWorkspace.mockResolvedValue({
      placements,
      groups: [
        group("not_requested", [notRequested]),
        group("requested", [canceled, inconsistent, unauthorized]),
      ],
    });
    mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map(
      placements.map((row) => [
        row.id,
        [recoveryRow({
          placementId: row.id,
          canRetryFinalize: false,
        })],
      ]),
    ));

    const html = renderToStaticMarkup(await ArtworkPage());

    expect(html.match(/Recovery for/g)).toHaveLength(4);
    expect(html).not.toContain("Retry verification");
    expect(html.match(/Abandon reservation/g)).toHaveLength(4);
    expect(html).not.toContain('aria-label="Upload artwork asset');
  });
});

function recoveryRow(overrides: Record<string, unknown> = {}) {
  return {
    intakeId: "81000000-0000-4000-8000-000000000001",
    placementId: "uploaded-safe",
    status: "reserved",
    assetRoleLabel: "Front panel",
    originalFilename: "final-front.png",
    expectedMimeType: "image/png",
    expectedByteSizeLabel: "2 MiB",
    createdAtLabel: "Jan 1, 2028, 10:00 AM",
    expiresAtLabel: "Jan 2, 2028, 10:00 AM",
    uploadedAtLabel: null,
    createdByCurrentMembership: true,
    storageObjectPresent: true,
    canRetryFinalize: true,
    canAbandon: true,
    reservationState: "active_object_present",
    ...overrides,
  };
}
