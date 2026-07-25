import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type {
  ArtworkPlacementViewModel,
  ArtworkStatusGroupViewModel,
} from "@/lib/view-models/artwork";

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  getArtworkWorkspace: vi.fn(),
}));

vi.mock("@/lib/auth", () => ({
  getCurrentContext: mocks.getCurrentContext,
}));
vi.mock("@/lib/query", () => ({
  getArtworkWorkspace: mocks.getArtworkWorkspace,
}));
vi.mock("@/components/artwork/request-artwork-form", () => ({
  RequestArtworkForm: () => (
    <form aria-label="Request artwork form">
      <button type="submit">Request artwork</button>
    </form>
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

describe("artwork page action integrity", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.getCurrentContext.mockResolvedValue({
      supabase: {},
      organizationId: "20000000-0000-4000-8000-000000000001",
      membership: { id: "member-1", role: "owner", status: "active" },
    });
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
});
