import { describe, expect, it } from "vitest";
import { ARTWORK_NEEDS_ATTENTION_STATUS, buildArtworkWorkspace, formatBytes, formatDateTime, type ArtworkStatus, type ArtworkWorkspaceRawData, type ArtworkWorkspaceRawPackage, type ArtworkWorkspaceRawPlacement, type ArtworkWorkspaceRawVersion } from "./artwork";

const now = new Date("2026-07-19T12:00:00Z");
const activeOwner = { id: "membership-owner", role: "owner", status: "active" };

function placement(overrides: Partial<ArtworkWorkspaceRawPlacement> = {}): ArtworkWorkspaceRawPlacement {
  return {
    id: "placement-1",
    status: "reserved",
    canceled_at: null,
    artwork_status: "requested",
    campaign_id: "campaign-1",
    campaign_slot_id: "slot-1",
    advertiser_id: "advertiser-1",
    opportunity_id: "opportunity-1",
    assigned_membership_id: "membership-sales-placement",
    ...overrides,
  };
}

function artworkPackage(overrides: Partial<ArtworkWorkspaceRawPackage> = {}): ArtworkWorkspaceRawPackage {
  return {
    id: "package-1",
    placement_id: "placement-1",
    requirement_summary: "Logo and offer",
    required_asset_count: 2,
    requested_at: "2026-07-18T10:00:00Z",
    due_at: "2026-07-19T10:00:00Z",
    requested_by_membership_id: "membership-owner",
    current_version_id: null,
    ...overrides,
  };
}

function version(overrides: Partial<ArtworkWorkspaceRawVersion> = {}): ArtworkWorkspaceRawVersion {
  return {
    id: "version-1",
    artwork_package_id: "package-1",
    version_number: 1,
    submission_source: "staff_entered",
    submitted_at: "2026-07-19T10:00:00Z",
    submitted_by_membership_id: "membership-designer",
    notes: null,
    ...overrides,
  };
}

function raw(overrides: Partial<ArtworkWorkspaceRawData> = {}): ArtworkWorkspaceRawData {
  return {
    placements: [placement()],
    campaigns: [{ id: "campaign-1", name: "Spring Mailer", territory: "Ohio Valley", publication_date: "2026-08-15" }],
    advertisers: [{ id: "advertiser-1", name: "Atlas Dental", category: "Dental" }],
    opportunities: [{ id: "opportunity-1", assigned_membership_id: "membership-sales-opportunity" }],
    slots: [{ id: "slot-1", identifier: "Slot 1", side_or_section: "Front" }],
    memberships: [
      { id: "membership-owner", role: "owner", status: "active", display_name: "Olivia Owner" },
      { id: "membership-sales-placement", role: "salesperson", status: "active", display_name: "Parker Placement" },
      { id: "membership-sales-opportunity", role: "salesperson", status: "active", display_name: "Oscar Opportunity" },
      { id: "membership-designer", role: "designer", status: "active", display_name: "Devon Designer" },
      { id: "membership-former", role: "designer", status: "archived", display_name: "Fran Former" },
      { id: "membership-blank", role: "designer", status: "active", display_name: " " },
    ],
    packages: [artworkPackage()],
    versions: [],
    assets: [],
    ...overrides,
  };
}

function buildOne(overrides: Partial<ArtworkWorkspaceRawData> = {}, actor = activeOwner) {
  return buildArtworkWorkspace(raw(overrides), actor, now).placements[0];
}

function consistentReceived(status: ArtworkStatus = "received"): Partial<ArtworkWorkspaceRawData> {
  return {
    placements: [placement({ artwork_status: status })],
    packages: [artworkPackage({ current_version_id: "version-1" })],
    versions: [version()],
  };
}

const labels = (actions: { label: string }[]) => actions.map((action) => action.label);

const expectWarning = (warnings: string[], text: string) => expect(warnings.some((warning) => warning.includes(text))).toBe(true);

describe("artwork workspace view model", () => {
  it("groups accepted statuses and adds a fallback only for unknown runtime data", () => {
    const workspace = buildArtworkWorkspace(raw({
      placements: [
        placement({ id: "not", artwork_status: "not_requested" }),
        placement({ id: "unknown", artwork_status: "unexpected_runtime_status" }),
      ],
      packages: [],
    }), activeOwner, now);

    expect(workspace.groups.map((group) => group.status)).toEqual(["not_requested", "requested", "received", "revision_required", "approved", "print_ready", ARTWORK_NEEDS_ATTENTION_STATUS]);
    expect(workspace.groups.find((group) => group.status === ARTWORK_NEEDS_ATTENTION_STATUS)?.placements).toHaveLength(1);
  });

  it.each<ArtworkStatus>(["not_requested", "requested", "revision_required", "received", "approved", "print_ready"])("suppresses actions and overdue for canceled %s placements", (status) => {
    const consistentState = status === "not_requested" ? { packages: [] } : status === "requested" ? {} : consistentReceived(status);
    const item = buildOne({
      ...consistentState,
      placements: [placement({ artwork_status: status, status: "canceled", canceled_at: "2026-07-19T11:00:00Z" })],
    });

    expect(item.actions).toEqual([]);
    expect(item.isOverdue).toBe(false);
    expectWarning(item.warnings, "canceled");
  });

  it("suppresses actions for inconsistent status/package/current-version combinations", () => {
    const notRequestedWithPackage = buildOne({ placements: [placement({ artwork_status: "not_requested" })] });
    const requestedWithoutPackage = buildOne({ packages: [] });
    const requestedWithHistory = buildOne({ packages: [artworkPackage({ current_version_id: "version-1" })], versions: [version()] });
    const revisionMissingCurrent = buildOne({ placements: [placement({ artwork_status: "revision_required" })] });
    const receivedMissingCurrent = buildOne({ placements: [placement({ artwork_status: "received" })], versions: [version()] });
    const approvedMissingCurrent = buildOne({ placements: [placement({ artwork_status: "approved" })], versions: [version()] });

    expectWarning(notRequestedWithPackage.warnings, "not requested");
    expect(labels(notRequestedWithPackage.actions)).not.toContain("Request artwork");
    expectWarning(requestedWithoutPackage.warnings, "package details are unavailable");
    expect(labels(requestedWithoutPackage.actions)).not.toContain("Record received version");
    expectWarning(requestedWithHistory.warnings, "still requested");
    expect(requestedWithHistory.actions).toEqual([]);
    expectWarning(revisionMissingCurrent.warnings, "Current artwork version is unavailable");
    expect(labels(revisionMissingCurrent.actions)).not.toContain("Submit revised version");
    expectWarning(receivedMissingCurrent.warnings, "Current artwork version is unavailable");
    expect(labels(receivedMissingCurrent.actions)).not.toContain("Request revision");
    expect(labels(receivedMissingCurrent.actions)).not.toContain("Approve artwork");
    expectWarning(approvedMissingCurrent.warnings, "Current artwork version is unavailable");
    expect(labels(approvedMissingCurrent.actions)).not.toContain("Mark print ready");
  });

  it("applies role-aware actions only after consistency and assignment checks pass", () => {
    const owner = buildOne(consistentReceived(), { id: "membership-owner", role: "owner", status: "active" });
    const administrator = buildOne(consistentReceived(), { id: "membership-admin", role: "administrator", status: "active" });
    const manager = buildOne(consistentReceived(), { id: "membership-manager", role: "sales_manager", status: "active" });
    const designer = buildOne(consistentReceived(), { id: "membership-designer", role: "designer", status: "active" });
    expect(labels(owner.actions)).toEqual(["Request revision", "Approve artwork"]);
    expect(owner.canRequestCurrentArtworkRevision).toBe(true);
    expect(owner.canApproveCurrentArtwork).toBe(true);
    expect(owner.canReleaseCurrentArtworkForPrint).toBe(false);
    expect(labels(administrator.actions)).toEqual(["Request revision", "Approve artwork"]);
    expect(administrator.canRequestCurrentArtworkRevision).toBe(true);
    expect(administrator.canApproveCurrentArtwork).toBe(true);
    expect(administrator.canReleaseCurrentArtworkForPrint).toBe(false);
    expect(labels(manager.actions)).toEqual(["Request revision"]);
    expect(manager.canRequestCurrentArtworkRevision).toBe(true);
    expect(manager.canApproveCurrentArtwork).toBe(false);
    expect(manager.canReleaseCurrentArtworkForPrint).toBe(false);
    expect(labels(designer.actions)).toEqual(["Request revision"]);
    expect(designer.canRequestCurrentArtworkRevision).toBe(true);
    expect(designer.canApproveCurrentArtwork).toBe(false);
    const approvedDesigner = buildOne(consistentReceived("approved"), { id: "membership-designer", role: "designer", status: "active" });
    expect(labels(approvedDesigner.actions)).toEqual(["Mark print ready"]);
    expect(approvedDesigner.canReleaseCurrentArtworkForPrint).toBe(true);
    const finance = buildOne(consistentReceived(), { id: "membership-finance", role: "finance", status: "active" });
    const advertiser = buildOne(consistentReceived(), { id: "membership-advertiser", role: "advertiser", status: "active" });
    expect(finance.actions).toEqual([]);
    expect(finance.canRequestCurrentArtworkRevision).toBe(false);
    expect(finance.canApproveCurrentArtwork).toBe(false);
    expect(finance.canReleaseCurrentArtworkForPrint).toBe(false);
    expect(advertiser.actions).toEqual([]);
    expect(advertiser.canRequestCurrentArtworkRevision).toBe(false);
    expect(advertiser.canApproveCurrentArtwork).toBe(false);
    expect(advertiser.canReleaseCurrentArtworkForPrint).toBe(false);
  });

  it.each([
    ["owner", { id: "membership-owner", role: "owner", status: "active" }, true],
    ["administrator", { id: "membership-admin", role: "administrator", status: "active" }, true],
    ["designer", { id: "membership-designer", role: "designer", status: "active" }, true],
    ["sales manager", { id: "membership-manager", role: "sales_manager", status: "active" }, false],
    ["placement-assigned salesperson", { id: "membership-sales-placement", role: "salesperson", status: "active" }, false],
    ["opportunity-assigned salesperson", { id: "membership-sales-opportunity", role: "salesperson", status: "active" }, false],
    ["unassigned salesperson", { id: "membership-unassigned", role: "salesperson", status: "active" }, false],
    ["finance", { id: "membership-finance", role: "finance", status: "active" }, false],
    ["advertiser", { id: "membership-advertiser", role: "advertiser", status: "active" }, false],
    ["inactive owner", { id: "membership-owner", role: "owner", status: "inactive" }, false],
  ] as const)("derives print-ready release eligibility for %s", (_label, actor, expected) => {
    const item = buildOne(consistentReceived("approved"), actor);

    expect(item.canReleaseCurrentArtworkForPrint).toBe(expected);
  });

  it.each<ArtworkStatus>([
    "not_requested",
    "requested",
    "received",
    "revision_required",
    "print_ready",
  ])("denies print-ready release eligibility for %s placements", (status) => {
    const state = status === "not_requested"
      ? { placements: [placement({ artwork_status: status })], packages: [], versions: [] }
      : status === "requested"
        ? { placements: [placement({ artwork_status: status })] }
        : consistentReceived(status);

    expect(buildOne(state).canReleaseCurrentArtworkForPrint).toBe(false);
  });

  it("fails print-ready release eligibility closed for invalid current-version state", () => {
    const states = [
      buildOne({ placements: [placement({ artwork_status: "approved", status: "canceled", canceled_at: "2026-07-19T11:00:00Z" })], packages: [artworkPackage({ current_version_id: "version-1" })], versions: [version()] }),
      buildOne({ placements: [placement({ artwork_status: "approved" })], packages: [], versions: [] }),
      buildOne({ placements: [placement({ artwork_status: "approved" })], packages: [artworkPackage({ id: "package-a" }), artworkPackage({ id: "package-b" })], versions: [] }),
      buildOne({ placements: [placement({ artwork_status: "approved" })], packages: [artworkPackage({ current_version_id: null })], versions: [version()] }),
      buildOne({ placements: [placement({ artwork_status: "approved" })], packages: [artworkPackage({ current_version_id: "missing-version" })], versions: [version()] }),
      buildOne({ placements: [placement({ artwork_status: "approved" })], packages: [artworkPackage({ current_version_id: "version-other" })], versions: [version({ id: "version-other", artwork_package_id: "package-other" })] }),
      buildOne({ ...consistentReceived("approved"), packages: [artworkPackage({ current_version_id: "version-a" })], versions: [version({ id: "version-b", version_number: 2, artwork_package_id: "package-1" }), version({ id: "version-a", version_number: 2, artwork_package_id: "package-1" })] }),
      buildOne({ ...consistentReceived("approved"), versions: [version({ version_number: 0, submitted_at: "not-a-date" })] }),
      buildOne({ ...consistentReceived("approved"), assets: [{ id: "bad-asset-id", artwork_version_id: "version-1", asset_role: "logo", original_filename: "logo.png", mime_type: "image/png", byte_size: 1536, metadata: {} }] }),
    ];

    for (const item of states) {
      expect(item.canReleaseCurrentArtworkForPrint).toBe(false);
    }
  });

  it("does not make historical versions print-ready release targets", () => {
    const item = buildOne({
      ...consistentReceived("approved"),
      packages: [artworkPackage({ current_version_id: "version-2" })],
      versions: [
        version({ id: "version-1", version_number: 1 }),
        version({ id: "version-2", version_number: 2 }),
      ],
    });

    expect(item.canReleaseCurrentArtworkForPrint).toBe(true);
    expect(item.package?.currentVersion?.id).toBe("version-2");
    expect(item.package?.versions.find((entry) => entry.id === "version-1")?.isCurrent).toBe(false);
  });

  it("authorizes assigned Salespeople through placement or same-organization opportunity assignment only", () => {
    const requested = raw();
    const received = raw(consistentReceived());

    expect(labels(buildArtworkWorkspace(requested, { id: "membership-sales-placement", role: "salesperson", status: "active" }, now).placements[0].actions)).toEqual(["Record received version"]);
    const placementAssigned = buildArtworkWorkspace(received, { id: "membership-sales-placement", role: "salesperson", status: "active" }, now).placements[0];
    expect(labels(placementAssigned.actions)).toEqual(["Request revision"]);
    expect(placementAssigned.canRequestCurrentArtworkRevision).toBe(true);
    expect(placementAssigned.canApproveCurrentArtwork).toBe(false);
    expect(labels(buildArtworkWorkspace(requested, { id: "membership-sales-opportunity", role: "salesperson", status: "active" }, now).placements[0].actions)).toEqual(["Record received version"]);
    const opportunityAssigned = buildArtworkWorkspace(received, { id: "membership-sales-opportunity", role: "salesperson", status: "active" }, now).placements[0];
    expect(labels(opportunityAssigned.actions)).toEqual(["Request revision"]);
    expect(opportunityAssigned.canRequestCurrentArtworkRevision).toBe(true);
    expect(opportunityAssigned.canApproveCurrentArtwork).toBe(false);
    expect(buildArtworkWorkspace(requested, { id: "membership-other", role: "salesperson", status: "active" }, now).placements[0].actions).toEqual([]);
    expect(buildArtworkWorkspace(requested, { id: "membership-sales-placement", role: "salesperson", status: "archived" }, now).placements[0].actions).toEqual([]);
    expect(buildArtworkWorkspace(raw({ opportunities: [{ id: "unrelated-opportunity", assigned_membership_id: "membership-sales-opportunity" }] }), { id: "membership-sales-opportunity", role: "salesperson", status: "active" }, now).placements[0].actions).toEqual([]);
  });

  it("fails current artwork review eligibility closed for invalid page state", () => {
    const states = [
      buildOne(consistentReceived("revision_required")),
      buildOne(consistentReceived("approved")),
      buildOne(consistentReceived("print_ready")),
      buildOne({ placements: [placement({ artwork_status: "received", status: "canceled", canceled_at: "2026-07-19T11:00:00Z" })], packages: [artworkPackage({ current_version_id: "version-1" })], versions: [version()] }),
      buildOne({ placements: [placement({ artwork_status: "received" })], packages: [], versions: [] }),
      buildOne({ placements: [placement({ artwork_status: "received" })], packages: [artworkPackage({ id: "package-a" }), artworkPackage({ id: "package-b" })], versions: [] }),
      buildOne({ placements: [placement({ artwork_status: "received" })], packages: [artworkPackage({ current_version_id: null })], versions: [version()] }),
      buildOne({ placements: [placement({ artwork_status: "received" })], packages: [artworkPackage({ current_version_id: "missing-version" })], versions: [version()] }),
      buildOne({ placements: [placement({ artwork_status: "received" })], packages: [artworkPackage({ current_version_id: "version-other" })], versions: [version({ id: "version-other", artwork_package_id: "package-other" })] }),
      buildOne({ ...consistentReceived(), assets: [{ id: "bad-asset-id", artwork_version_id: "version-1", asset_role: "logo", original_filename: "logo.png", mime_type: "image/png", byte_size: 1536, metadata: {} }] }),
    ];

    for (const item of states) {
      expect(item.canRequestCurrentArtworkRevision).toBe(false);
      expect(item.canApproveCurrentArtwork).toBe(false);
    }
  });

  it("marks only uncanceled requested placements with valid past package due dates as overdue", () => {
    expect(buildOne().isOverdue).toBe(true);
    expect(buildOne({ packages: [artworkPackage({ due_at: "2026-07-20T10:00:00Z" })] }).isOverdue).toBe(false);
    expect(buildOne({ placements: [placement({ status: "canceled", canceled_at: "2026-07-19T11:00:00Z" })] }).isOverdue).toBe(false);
    expect(buildOne({ ...consistentReceived("revision_required"), packages: [artworkPackage({ current_version_id: "version-1", due_at: "2026-07-18T10:00:00Z" })] }).isOverdue).toBe(false);
    expect(buildOne({ ...consistentReceived("received"), packages: [artworkPackage({ current_version_id: "version-1", due_at: "2026-07-18T10:00:00Z" })] }).isOverdue).toBe(false);
    expect(buildOne({ ...consistentReceived("approved"), packages: [artworkPackage({ current_version_id: "version-1", due_at: "2026-07-18T10:00:00Z" })] }).isOverdue).toBe(false);
    expect(buildOne({ ...consistentReceived("print_ready"), packages: [artworkPackage({ current_version_id: "version-1", due_at: "2026-07-18T10:00:00Z" })] }).isOverdue).toBe(false);
    expect(buildOne({ packages: [artworkPackage({ due_at: "not-a-date" })] }).isOverdue).toBe(false);
    expect(buildOne({ packages: [artworkPackage({ due_at: "" })] }).isOverdue).toBe(false);
  });

  it("handles package and version integrity defensively without selecting arbitrary rows", () => {
    const duplicatePackages = buildOne({ packages: [artworkPackage({ id: "package-a" }), artworkPackage({ id: "package-b" })] });
    const missingPointer = buildOne({ placements: [placement({ artwork_status: "received" })], versions: [version({ id: "version-10", version_number: 10 })] });
    const missingVersion = buildOne({ placements: [placement({ artwork_status: "received" })], packages: [artworkPackage({ current_version_id: "missing-version" })], versions: [version()] });
    const ordered = buildOne({ ...consistentReceived(), packages: [artworkPackage({ current_version_id: "version-9" })], versions: [version({ id: "version-1", version_number: 1 }), version({ id: "version-10", version_number: 10 }), version({ id: "version-9", version_number: 9 }), version({ id: "version-2", version_number: 2 })] });
    const duplicateVersions = buildOne({ ...consistentReceived("received"), packages: [artworkPackage({ current_version_id: "version-a" })], versions: [version({ id: "version-b", version_number: 2, artwork_package_id: "package-1" }), version({ id: "version-a", version_number: 2, artwork_package_id: "package-1" })] });
    const exactCurrent = buildOne({ ...consistentReceived(), packages: [artworkPackage({ current_version_id: "version-old" })], versions: [version({ id: "version-new", version_number: 10 }), version({ id: "version-old", version_number: 1 })] });
    const outsidePackage = buildOne({ placements: [placement({ artwork_status: "received" })], packages: [artworkPackage({ current_version_id: "version-other" })], versions: [version({ id: "version-1", artwork_package_id: "package-1" }), version({ id: "version-other", artwork_package_id: "package-other" })] });

    expect(duplicatePackages.package).toBeNull();
    expectWarning(duplicatePackages.warnings, "Multiple artwork packages");
    expect(duplicatePackages.actions).toEqual([]);
    expect(missingPointer.currentVersionNumber).toBeNull();
    expectWarning(missingPointer.warnings, "Current artwork version is unavailable");
    expect(missingPointer.actions).toEqual([]);
    expectWarning(missingVersion.warnings, "does not reference an available version");
    expect(missingVersion.actions).toEqual([]);
    expect(ordered.package?.versions.map((item) => item.versionNumber)).toEqual([10, 9, 2, 1]);
    expectWarning(duplicateVersions.warnings, "Duplicate artwork version numbers");
    expect(duplicateVersions.actions).toEqual([]);
    expect(duplicateVersions.package?.versions.map((item) => item.id)).toEqual(["version-a", "version-b"]);
    expect(duplicateVersions.package?.versions.map((item) => item.versionNumber)).toEqual([2, 2]);
    expect(duplicateVersions.package?.currentVersion?.id).toBe("version-a");
    expect(exactCurrent.currentVersionNumber).toBe(1);
    expect(exactCurrent.package?.currentVersion?.id).toBe("version-old");
    expectWarning(outsidePackage.warnings, "references another package");
    expect(outsidePackage.actions).toEqual([]);
  });

  it("keeps unknown statuses visible without exposing raw runtime values or actions", () => {
    const workspace = buildArtworkWorkspace(raw({ placements: [placement({ artwork_status: "totally_internal_bad_value" })] }), activeOwner, now);
    const item = workspace.groups.find((group) => group.status === ARTWORK_NEEDS_ATTENTION_STATUS)?.placements[0];

    expect(item).toBeDefined();
    expect(item?.artworkStatusLabel).toBe("Needs attention");
    expect(item?.actions).toEqual([]);
    expect(JSON.stringify(item)).not.toContain("totally_internal_bad_value");
  });

  it("resolves person names safely and never exposes membership identifiers as display labels", () => {
    const item = buildOne({
      placements: [placement({ assigned_membership_id: "membership-sales-placement" })],
      packages: [artworkPackage({ requested_by_membership_id: "membership-owner", current_version_id: "version-1" })],
      versions: [version({ submitted_by_membership_id: "membership-designer" })],
    });
    const inactive = buildOne({ placements: [placement({ assigned_membership_id: "membership-former" })] });
    const missing = buildOne({ placements: [placement({ assigned_membership_id: "membership-missing" })] });
    const blank = buildOne({ placements: [placement({ assigned_membership_id: "membership-blank" })] });

    expect(item.assignee).toBe("Parker Placement");
    expect(item.package?.requestedBy).toBe("Olivia Owner");
    expect(item.package?.currentVersion?.submitter).toBe("Devon Designer");
    expect(inactive.assignee).toBe("Former member");
    expect(missing.assignee).toBe("Unavailable member");
    expect(blank.assignee).toBe("Unavailable member");
    const serialized = JSON.stringify({ assignee: item.assignee, requestedBy: item.package?.requestedBy, submitter: item.package?.currentVersion?.submitter });
    expect(serialized).not.toContain("membership-");
  });

  it("excludes forbidden storage and secret fields from the client model", () => {
    const workspace = buildArtworkWorkspace(raw({
      placements: [placement({ artwork_status: "received" })],
      packages: [artworkPackage({ current_version_id: "version-1" })],
      versions: [version()],
      assets: [{ id: "82000000-0000-4000-8000-000000000001", artwork_version_id: "version-1", asset_role: "logo", original_filename: "logo.png", mime_type: "image/png", byte_size: 1536, metadata: { width_px: 800, signed_url: "secret", secret_metadata_key: "hidden" }, storage_bucket: "private", storage_object_path: "path/logo.png", sha256_checksum: "abc", signed_url: "secret" } as never],
    }), activeOwner, now);

    const serialized = JSON.stringify(workspace);
    expect(workspace.placements[0].package?.currentVersion?.assets[0]).toMatchObject({ byteSizeLabel: "1.5 KiB", metadata: [["Width", "800"]] });
    expect(serialized).not.toContain("storage_bucket");
    expect(serialized).not.toContain("storage_object_path");
    expect(serialized).not.toContain("sha256_checksum");
    expect(serialized).not.toContain("signed_url");
    expect(serialized).not.toContain("secret_metadata_key");
    expect(serialized).not.toContain("secret");
  });

  it("formats bytes, metadata, and invalid dates safely", () => {
    expect(formatBytes(0)).toBe("0 B");
    expect(formatBytes(1)).toBe("1 B");
    expect(formatBytes(1024)).toBe("1 KiB");
    expect(formatBytes(1536)).toBe("1.5 KiB");
    expect(formatBytes(1048576)).toBe("1 MiB");
    expect(formatBytes(104857600)).toBe("100 MiB");
    expect(formatBytes(-1)).toBe("0 B");
    expect(formatBytes("bad")).toBe("0 B");
    expect(formatDateTime("not-a-date")).toBe("Not available");

    const item = buildOne({
      placements: [placement({ artwork_status: "received" })],
      packages: [artworkPackage({ current_version_id: "version-1" })],
      versions: [version()],
      assets: [{ id: "82000000-0000-4000-8000-000000000001", artwork_version_id: "version-1", asset_role: "logo", original_filename: "logo.png", mime_type: "image/png", byte_size: -1, metadata: ["malformed"] }],
    });
    expect(item.package?.currentVersion?.assets[0].byteSizeLabel).toBe("0 B");
    expect(item.package?.currentVersion?.assets[0].metadata).toEqual([]);
  });

  it.each([
    ["owner", { id: "membership-owner", role: "owner", status: "active" }, true],
    ["administrator", { id: "membership-admin", role: "administrator", status: "active" }, true],
    ["sales manager", { id: "membership-manager", role: "sales_manager", status: "active" }, true],
    ["designer", { id: "membership-designer", role: "designer", status: "active" }, true],
    ["placement-assigned salesperson", { id: "membership-sales-placement", role: "salesperson", status: "active" }, true],
    ["opportunity-assigned salesperson", { id: "membership-sales-opportunity", role: "salesperson", status: "active" }, true],
    ["unassigned salesperson", { id: "membership-unassigned", role: "salesperson", status: "active" }, false],
    ["finance", { id: "membership-finance", role: "finance", status: "active" }, false],
    ["advertiser", { id: "membership-advertiser", role: "advertiser", status: "active" }, false],
    ["inactive owner profile", { id: "membership-owner", role: "owner", status: "inactive" }, false],
    ["inactive designer membership", { id: "membership-designer", role: "designer", status: "archived" }, false],
  ] as const)("applies secure history eligibility for %s", (_label, actor, expected) => {
    const item = buildOne({
      ...consistentReceived(),
      assets: [{
        id: "82000000-0000-4000-8000-000000000001",
        artwork_version_id: "version-1",
        asset_role: "logo",
        original_filename: "logo.png",
        mime_type: "image/png",
        byte_size: 1536,
        metadata: {},
      }],
    }, actor);

    expect(item.canAccessArtworkAssets).toBe(expected);
  });

  it("keeps canceled placement history eligible while workflow mutations remain unavailable", () => {
    const item = buildOne({
      ...consistentReceived("approved"),
      placements: [placement({
        artwork_status: "approved",
        status: "canceled",
        canceled_at: "2026-07-19T11:00:00Z",
      })],
      assets: [{
        id: "82000000-0000-4000-8000-000000000001",
        artwork_version_id: "version-1",
        asset_role: "proof",
        original_filename: "proof.pdf",
        mime_type: "application/pdf",
        byte_size: 2048,
        metadata: {},
      }],
    });

    expect(item.isCanceled).toBe(true);
    expect(item.canAccessArtworkAssets).toBe(true);
    expect(item.actions).toEqual([]);
    expectWarning(item.warnings, "historical context");
  });

  it.each([
    ["missing asset ID", { id: "" }],
    ["malformed asset ID", { id: "not-an-asset-id" }],
    ["duplicate asset ID", null],
    ["unsupported MIME", { mime_type: "text/plain" }],
    ["malformed MIME", { mime_type: " IMAGE/PNG " }],
    ["invalid filename", { original_filename: "../logo.png" }],
    ["invalid size", { byte_size: 0 }],
  ])("fails secure access closed for %s", (_label, assetOverride) => {
    const baseAsset = {
      id: "82000000-0000-4000-8000-000000000001",
      artwork_version_id: "version-1",
      asset_role: "logo",
      original_filename: "logo.png",
      mime_type: "image/png",
      byte_size: 1536,
      metadata: {},
    };
    const assets = assetOverride === null
      ? [baseAsset, { ...baseAsset }]
      : [{ ...baseAsset, ...assetOverride }];
    const item = buildOne({
      ...consistentReceived(),
      assets,
    });

    expect(item.canAccessArtworkAssets).toBe(false);
    expect(item.package?.versions[0].assets.every(
      (asset) => !asset.accessEligible,
    )).toBe(true);
    expectWarning(item.warnings, "could not be verified");
    expect(item.package?.versions[0].assets.every(
      (asset) => asset.id === null,
    )).toBe(true);
  });

  it("keeps SVG download-eligible but does not classify unknown MIME as accessible", () => {
    const svg = buildOne({
      ...consistentReceived(),
      assets: [{
        id: "82000000-0000-4000-8000-000000000001",
        artwork_version_id: "version-1",
        asset_role: "logo",
        original_filename: "logo.svg",
        mime_type: "image/svg+xml",
        byte_size: 1536,
        metadata: {},
      }],
    });
    const unknown = buildOne({
      ...consistentReceived(),
      assets: [{
        id: "82000000-0000-4000-8000-000000000002",
        artwork_version_id: "version-1",
        asset_role: "logo",
        original_filename: "logo.bin",
        mime_type: "application/octet-stream",
        byte_size: 1536,
        metadata: {},
      }],
    });

    expect(svg.package?.versions[0].assets[0].accessEligible).toBe(true);
    expect(svg.canAccessArtworkAssets).toBe(true);
    expect(unknown.package?.versions[0].assets[0].accessEligible).toBe(false);
    expect(unknown.canAccessArtworkAssets).toBe(false);
  });
});
