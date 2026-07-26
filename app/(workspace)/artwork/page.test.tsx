import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type {
  ArtworkPlacementViewModel,
  ArtworkStatusGroupViewModel,
} from "@/lib/view-models/artwork";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  getArtworkWorkspace: vi.fn(),
  getArtworkAssetIntakeRecovery: vi.fn(),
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

describe("artwork page action integrity", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.getCurrentContext.mockResolvedValue({
      supabase: {},
      organizationId: "20000000-0000-4000-8000-000000000001",
      membership: { id: "member-1", role: "owner", status: "active" },
    });
    mocks.getArtworkAssetIntakeRecovery.mockResolvedValue(new Map());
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

  it("renders recording, revision, approval, and print-ready actions as disabled read-only controls", async () => {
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
      "Mark print ready",
    ]) {
      expect(html).toContain(`Action available: ${label}`);
    }
    expect(html.match(/disabled=""/g)).toHaveLength(5);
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
