import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  load: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/managed-lead-detail", () => ({ loadManagedLeadDetail: mocks.load }));
vi.mock("@/components/pipeline/managed-lead-detail", () => ({
  ManagedLeadDetailView: ({ snapshot }: { snapshot: { lead: { businessName: string } } }) => (
    <div>{snapshot.lead.businessName}</div>
  ),
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ManagedLeadDetailPage from "./page";

const leadKey = `msp1_${"a".repeat(64)}`;

beforeEach(() => {
  vi.clearAllMocks();
  mocks.load.mockResolvedValue({ lead: { viewer: "provider", businessName: "Atlas Dental" } });
});
describe("managed lead detail page", () => {
  it("loads one exact actor-bound key and renders the provider boundary", async () => {
    const html = renderToStaticMarkup(await ManagedLeadDetailPage({ params: Promise.resolve({ leadKey }) }));
    expect(html).toContain("Managed sales");
    expect(html).toContain("Lead Detail and Contact History");
    expect(html).toContain("Atlas Dental");
    expect(mocks.load).toHaveBeenCalledWith(leadKey, 50);
  });

  it("renders the direct Client heading from the authoritative viewer projection", async () => {
    mocks.load.mockResolvedValue({ lead: { viewer: "client", businessName: "Atlas Dental" } });
    const html = renderToStaticMarkup(await ManagedLeadDetailPage({ params: Promise.resolve({ leadKey }) }));
    expect(html).toContain("Client lead activity");
  });

  it("rejects malformed keys before loading authority", async () => {
    await expect(ManagedLeadDetailPage({ params: Promise.resolve({ leadKey: "msp1_bad" }) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.load).not.toHaveBeenCalled();
  });

  it.each(["missing", "failure"])("coarsens %s detail to the same not-found boundary", async (kind) => {
    if (kind === "missing") mocks.load.mockResolvedValueOnce(null);
    else mocks.load.mockRejectedValueOnce(new Error("private SQLSTATE and assignment_id"));
    await expect(ManagedLeadDetailPage({ params: Promise.resolve({ leadKey }) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledOnce();
  });
});
