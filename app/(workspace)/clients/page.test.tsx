import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));

const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadClients: vi.fn(),
  loadClientAccountOwnerOptions: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/client-access", () => ({
  loadClients: mocks.loadClients,
  loadClientAccountOwnerOptions: mocks.loadClientAccountOwnerOptions,
}));
vi.mock("@/components/clients/administration-controls", () => ({
  CreateClientControl: () => <div>New Client</div>,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientsPage from "./page";

const clientId = "40000000-0000-4000-8000-000000000001";
const client = {
  clientId,
  name: "Smith Plumbing",
  status: "active",
  primaryAccountOwnerDisplayName: "Sam Sales",
  hasAccountOwner: true,
  isAdvertiser: true,
  advertiserStatus: "archived",
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canAssignOwner: true,
  canArchive: true,
} as const;

async function renderPage(status?: string | string[]) {
  return renderToStaticMarkup(await ClientsPage({
    searchParams: Promise.resolve({ status }),
  }));
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" } });
  mocks.loadClients.mockResolvedValue([client]);
  mocks.loadClientAccountOwnerOptions.mockResolvedValue([]);
});

describe("Clients workspace", () => {
  it("performs exactly one role-safe directory read and renders safe columns", async () => {
    const html = await renderPage();
    expect(mocks.loadClients).toHaveBeenCalledTimes(1);
    expect(mocks.loadClients).toHaveBeenCalledWith("active");
    expect(mocks.loadClientAccountOwnerOptions).toHaveBeenCalledOnce();
    expect(html).toContain("New Client");
    for (const label of ["Smith Plumbing", "Sam Sales", "Advertiser", "Archived", "Open"]) {
      expect(html).toContain(label);
    }
    expect(html).toContain(`href="/clients/${clientId}"`);
    expect(html.replace(/<[^>]+>/g, "")).not.toContain(clientId);
    for (const forbidden of ["Membership ID", "Organization ID", "Profile", "service count", "financial count"]) {
      expect(html).not.toContain(forbidden);
    }
  });

  it.each([
    ["archived", "archived"],
    ["all", "all"],
    ["unexpected", "active"],
  ])("resolves %s to one %s server scope read", async (input, expected) => {
    await renderPage(input);
    expect(mocks.loadClients).toHaveBeenCalledOnce();
    expect(mocks.loadClients).toHaveBeenCalledWith(expected);
  });

  it("does not treat repeated query values as a valid scope", async () => {
    await renderPage(["active", "archived"]);
    expect(mocks.loadClients).toHaveBeenCalledWith("active");
  });

  it("uses scope-specific empty copy without hidden totals", async () => {
    mocks.loadClients.mockResolvedValue([]);
    const html = await renderPage("archived");
    expect(html).toContain("No archived Clients are visible in this view.");
    expect(html).not.toContain("0 Clients");
  });

  it("denies Designer before making a directory read", async () => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role: "designer" } });
    await expect(renderPage()).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadClients).not.toHaveBeenCalled();
  });

  it.each(["finance", "salesperson"])("does not expose Client creation to %s", async (role) => {
    mocks.getCurrentContext.mockResolvedValue({ membership: { role } });
    const html = await renderPage();
    expect(html).not.toContain("New Client");
    expect(mocks.loadClientAccountOwnerOptions).not.toHaveBeenCalled();
  });
});
