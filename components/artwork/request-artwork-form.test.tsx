import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { useActionState } from "react";
import { canRenderRequestArtworkForm } from "@/app/(workspace)/artwork/page";
import { createArtworkRequestAction, normalizeArtworkRequestFormData, RequestArtworkForm } from "./request-artwork-form";
import type { ActionState } from "@/lib/validation";
import { buildArtworkWorkspace, type ArtworkPlacementViewModel, type ArtworkWorkspaceRawData } from "@/lib/view-models/artwork";

vi.mock("@/components/application-shell/direct-mail-boundary", () => ({
  requireDirectMailAccess: vi.fn().mockResolvedValue(undefined),
}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: vi.fn() }));
vi.mock("@/lib/query", () => ({ getArtworkWorkspace: vi.fn() }));
vi.mock("@/lib/supabase/storage-admin", () => ({
  createStorageAdminClient: vi.fn(),
}));
vi.mock("next/link", () => ({ default: ({ href, children, className }: { href: string; children: React.ReactNode; className?: string }) => <a href={href} className={className}>{children}</a> }));
vi.mock("react", async (importActual) => {
  const actual = await importActual<typeof import("react")>();
  return { ...actual, useActionState: vi.fn() };
});

const placementId = "80000000-0000-4000-8000-000000000001";
const useActionStateMock = vi.mocked(useActionState);

function placement(overrides: Partial<ArtworkPlacementViewModel> = {}): ArtworkPlacementViewModel {
  return {
    id: placementId,
    campaignId: "50000000-0000-4000-8000-000000000001",
    campaignName: "Spring Mailer",
    campaignDetail: "Ohio Valley",
    advertiserName: "Atlas Dental",
    advertiserDetail: "Dental",
    opportunityId: "70000000-0000-4000-8000-000000000001",
    slotLabel: "Slot 1",
    placementStatus: "reserved",
    isCanceled: false,
    artworkStatus: "not_requested",
    artworkStatusLabel: "Not requested",
    dueAtLabel: "No request due date",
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
    actions: [{ label: "Request artwork", available: true }],
    warnings: [],
    ...overrides,
  };
}

function rawWorkspace(overrides: Partial<ArtworkWorkspaceRawData> = {}): ArtworkWorkspaceRawData {
  return {
    placements: [{ id: placementId, status: "reserved", canceled_at: null, artwork_status: "not_requested", campaign_id: "50000000-0000-4000-8000-000000000001", campaign_slot_id: "60000000-0000-4000-8000-000000000001", advertiser_id: "40000000-0000-4000-8000-000000000001", opportunity_id: "70000000-0000-4000-8000-000000000001", assigned_membership_id: "30000000-0000-4000-8000-000000000005" }],
    campaigns: [{ id: "50000000-0000-4000-8000-000000000001", name: "Spring Mailer", territory: "Ohio Valley", publication_date: "2028-03-05" }],
    advertisers: [{ id: "40000000-0000-4000-8000-000000000001", name: "Atlas Dental", category: "Dental" }],
    opportunities: [{ id: "70000000-0000-4000-8000-000000000001", assigned_membership_id: "30000000-0000-4000-8000-000000000006" }],
    slots: [{ id: "60000000-0000-4000-8000-000000000001", identifier: "Slot 1", side_or_section: "Front" }],
    memberships: [],
    packages: [],
    versions: [],
    assets: [],
    ...overrides,
  };
}

function builtPlacement(actor: { id: string; role: string; status: string }, rawOverrides: Partial<ArtworkWorkspaceRawData> = {}) {
  return buildArtworkWorkspace(rawWorkspace(rawOverrides), actor, new Date("2028-01-01T00:00:00Z")).placements[0];
}

function renderForm(state: ActionState = {}, pending = false) {
  useActionStateMock.mockReturnValue([state, vi.fn(), pending]);

  return renderToStaticMarkup(<RequestArtworkForm placementId={placementId} campaignName="Spring Mailer" advertiserName="Atlas Dental" artworkStatus="Not requested" />);
}

function requestForm(overrides: Record<string, string> = {}) {
  const form = new FormData();
  Object.entries({
    placementId,
    requirementSummary: "Send front and back print assets",
    requiredAssetCount: "2",
    dueAt: "2028-03-04T09:30",
    ...overrides,
  }).forEach(([key, value]) => form.set(key, value));
  return form;
}

describe("request artwork form visibility", () => {
  it.each([
    ["Owner", { id: "30000000-0000-4000-8000-000000000001", role: "owner", status: "active" }],
    ["Administrator", { id: "30000000-0000-4000-8000-000000000002", role: "administrator", status: "active" }],
    ["Sales Manager", { id: "30000000-0000-4000-8000-000000000003", role: "sales_manager", status: "active" }],
    ["Designer", { id: "30000000-0000-4000-8000-000000000004", role: "designer", status: "active" }],
    ["placement-assigned Salesperson", { id: "30000000-0000-4000-8000-000000000005", role: "salesperson", status: "active" }],
    ["opportunity-assigned Salesperson", { id: "30000000-0000-4000-8000-000000000006", role: "salesperson", status: "active" }],
  ])("renders for eligible %s", (_label, actor) => {
    expect(canRenderRequestArtworkForm(builtPlacement(actor))).toBe(true);
  });

  it.each([
    ["unassigned Salesperson", { id: "30000000-0000-4000-8000-000000000099", role: "salesperson", status: "active" }],
    ["Finance", { id: "30000000-0000-4000-8000-000000000007", role: "finance", status: "active" }],
    ["Advertiser", { id: "30000000-0000-4000-8000-000000000008", role: "advertiser", status: "active" }],
  ])("does not render for %s", (_label, actor) => {
    expect(canRenderRequestArtworkForm(builtPlacement(actor))).toBe(false);
  });

  it.each([
    ["canceled placement", [], { isCanceled: true }],
    ["inconsistent not requested plus package", [], { package: { id: "package-1", requirementSummary: "Logo", requiredAssetCount: 1, requestedAt: "2028-01-01T00:00:00Z", requestedAtLabel: "Jan 1, 2028", dueAt: "2028-01-02T00:00:00Z", dueAtLabel: "Jan 2, 2028", requestedBy: "Olivia Owner", currentVersion: null, versions: [] }, warnings: ["Artwork is marked not requested, but package details exist."] }],
    ["unknown status", [], { artworkStatus: "needs_attention", artworkStatusLabel: "Needs attention", warnings: ["Artwork status unavailable."] }],
    ["requested placement", [{ label: "Record received version", available: true }], { artworkStatus: "requested", artworkStatusLabel: "Requested" }],
  ] satisfies Array<[string, ArtworkPlacementViewModel["actions"], Partial<ArtworkPlacementViewModel>]>) ("does not render for %s", (_label, actions, overrides) => {
    expect(canRenderRequestArtworkForm(placement({ actions, ...overrides }))).toBe(false);
  });
});

describe("request artwork submission integration", () => {
  beforeEach(() => useActionStateMock.mockReset());

  it("submits only accepted field names and never includes organization data", async () => {
    const action = vi.fn().mockResolvedValue({ success: true, message: "Artwork requested." });
    const state = await createArtworkRequestAction(action)({}, requestForm());
    const submitted = action.mock.calls[0][1] as FormData;

    expect(state).toEqual({ success: true, message: "Artwork requested." });
    expect([...submitted.keys()].sort()).toEqual(["dueAt", "placementId", "requiredAssetCount", "requirementSummary"]);
    expect(submitted.get("placementId")).toBe(placementId);
    expect(submitted.has("organizationId")).toBe(false);
    expect(submitted.has("membershipId")).toBe(false);
    expect(submitted.has("opportunityAssignmentId")).toBe(false);
    expect(submitted.has("userId")).toBe(false);
    expect(String(submitted.get("dueAt"))).toMatch(/^2028-03-04T/);
  });

  it("leaves invalid date values for server validation and preserves submitted values", async () => {
    const action = vi.fn().mockResolvedValue({ message: "Review the artwork request.", errors: { dueAt: ["Invalid ISO datetime"] } });
    const state = await createArtworkRequestAction(action)({}, requestForm({ dueAt: "not-a-date" }));
    const submitted = action.mock.calls[0][1] as FormData;

    expect(submitted.get("dueAt")).toBe("not-a-date");
    expect(state.values?.dueAt).toBe("not-a-date");
    expect(state.values?.requirementSummary).toBe("Send front and back print assets");
    expect(state.values?.requiredAssetCount).toBe("2");
  });

  it("renders success state safely", () => {
    const html = renderForm({ success: true, message: "Artwork requested." });

    expect(html).toContain("Artwork requested.");
    expect(html).toContain("role=\"status\"");
    expect(html).not.toContain("request_placement_artwork");
  });

  it("maps field errors to their controls", () => {
    const html = renderForm({ message: "Review the artwork request.", errors: { requirementSummary: ["Requirement summary is required."], requiredAssetCount: ["At least one asset is required."], dueAt: ["Invalid datetime"] }, values: { requirementSummary: "", requiredAssetCount: "0", dueAt: "bad-date" } });

    expect(html).toContain("Requirement summary is required.");
    expect(html).toContain("At least one asset is required.");
    expect(html).toContain("Invalid datetime");
    expect(html).toMatch(/aria-describedby=\"[^\"]+-summary-help [^\"]+-summary-error\"/);
    expect(html).toMatch(/aria-describedby=\"[^\"]+-asset-count-error\"/);
    expect(html).toMatch(/aria-describedby=\"[^\"]+-due-help [^\"]+-due-error\"/);
  });

  it.each([
    "You are not authorized to perform that artwork transition.",
    "Artwork can only be requested from a not requested placement.",
    "Artwork has already been requested for this placement.",
    "The request could not be completed. Please try again.",
  ])("renders safe form errors: %s", (message) => {
    const html = renderForm({ message });

    expect(html).toContain(message);
    expect(html).toContain("role=\"alert\"");
    expect(html).not.toContain("Supabase");
    expect(html).not.toContain("PostgreSQL");
    expect(html).not.toContain("request_placement_artwork");
    expect(html).not.toContain("SQL");
  });

  it("disables the submit button while pending", () => {
    const html = renderForm({}, true);

    expect(html).toContain("disabled=\"\"");
    expect(html).toContain("aria-disabled=\"true\"");
    expect(html).toContain("Requesting artwork...");
  });

  it("does not introduce working controls for later artwork transitions", () => {
    expect(canRenderRequestArtworkForm(placement({ artworkStatus: "requested", actions: [{ label: "Record received version", available: true }] }))).toBe(false);
    expect(canRenderRequestArtworkForm(placement({ artworkStatus: "revision_required", actions: [{ label: "Submit revised version", available: true }] }))).toBe(false);
    expect(canRenderRequestArtworkForm(placement({ artworkStatus: "received", actions: [{ label: "Request revision", available: true }, { label: "Approve artwork", available: true }] }))).toBe(false);
    expect(canRenderRequestArtworkForm(placement({ artworkStatus: "approved", actions: [{ label: "Mark print ready", available: true }] }))).toBe(false);
  });

  it("does not render the placement UUID outside the required hidden field", () => {
    const html = renderForm();
    const withoutHiddenInput = html.replace(new RegExp(`<input type=\"hidden\" name=\"placementId\" value=\"${placementId}\"/>`), "");

    expect(withoutHiddenInput).not.toContain(placementId);
    expect(html).not.toContain(`id=\"${placementId}`);
    expect(html).not.toContain(`aria-labelledby=\"${placementId}`);
    expect(html).not.toContain(`aria-describedby=\"${placementId}`);
    expect(html).not.toContain(`data-${placementId}`);
    expect(html).not.toContain(`title=\"${placementId}`);
  });

  it("normalizes an unambiguous datetime-local exactly once in the browser time zone", () => {
    const previousTimeZone = process.env.TZ;
    process.env.TZ = "America/New_York";

    try {
      const normalized = normalizeArtworkRequestFormData(requestForm());

      expect(normalized.values.dueAt).toBe("2028-03-04T09:30");
      expect(normalized.formData.get("dueAt")).toBe("2028-03-04T14:30:00.000Z");
    } finally {
      if (previousTimeZone === undefined) delete process.env.TZ;
      else process.env.TZ = previousTimeZone;
    }
  });

  it.each([
    ["nonexistent", "2028-03-12T02:30"],
    ["repeated", "2028-11-05T01:30"],
  ])("leaves a %s daylight-saving local time for safe server validation", (_label, dueAt) => {
    const previousTimeZone = process.env.TZ;
    process.env.TZ = "America/New_York";

    try {
      const normalized = normalizeArtworkRequestFormData(requestForm({ dueAt }));

      expect(normalized.values.dueAt).toBe(dueAt);
      expect(normalized.formData.get("dueAt")).toBe(dueAt);
    } finally {
      if (previousTimeZone === undefined) delete process.env.TZ;
      else process.env.TZ = previousTimeZone;
    }
  });
});
