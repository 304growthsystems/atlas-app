// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  load: vi.fn(),
  loadWorkspaceModuleAccess: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
  QueryError: class QueryError extends Error {},
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/service-definitions", () => ({ loadServiceCatalog: mocks.load }));
vi.mock("@/lib/module-entitlements", () => ({
  loadWorkspaceModuleAccess: mocks.loadWorkspaceModuleAccess,
}));
vi.mock("@/lib/query", () => ({ ApplicationQueryError: mocks.QueryError }));
vi.mock("next/navigation", () => ({
  notFound: mocks.notFound,
  useRouter: () => ({ refresh: vi.fn() }),
}));

import ServicesPage from "./page";

const row = {
  serviceCode: "website_care",
  name: "Website Care",
  description: "Managed support.",
  status: "active" as const,
  createdAt: "2028-01-01T00:00:00.000Z",
  updatedAt: "2028-01-01T00:00:00.000Z",
  canEdit: true,
  canActivate: false,
  canRetire: true,
};

function arrange(role = "owner") {
  mocks.context.mockResolvedValue({ membership: { role } });
  mocks.load.mockResolvedValue([row]);
  mocks.loadWorkspaceModuleAccess.mockResolvedValue({ clientOperations: true, directMail: true });
}

describe("Service Catalog page", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    arrange();
  });

  afterEach(() => cleanup());

  it("loads the selected status scope and renders the authoritative projection", async () => {
    render(await ServicesPage({ searchParams: Promise.resolve({ status: "all" }) }));
    expect(mocks.load).toHaveBeenCalledWith("all");
    expect(screen.getByRole("heading", { level: 1, name: "Service Catalog" })).not.toBeNull();
    expect(screen.getByRole("heading", { level: 2, name: "Website Care" })).not.toBeNull();
    expect(screen.getByText("Add a Service")).not.toBeNull();
  });

  it("defaults invalid scopes safely and gives internal read-only roles no create control", async () => {
    arrange("designer");
    mocks.load.mockResolvedValue([{
      ...row,
      canEdit: false,
      canRetire: false,
    }]);
    render(await ServicesPage({ searchParams: Promise.resolve({ status: "unsafe" }) }));
    expect(mocks.load).toHaveBeenCalledWith("active");
    expect(screen.queryByText("Add a Service")).toBeNull();
    expect(screen.queryByRole("link", { name: "Assign from Clients" })).toBeNull();
    expect(screen.queryByText("Edit Service details")).toBeNull();
    expect(screen.queryByText("Retire Service")).toBeNull();
  });

  it("contains hidden status scopes for active-only roles", async () => {
    arrange("designer");
    render(await ServicesPage({ searchParams: Promise.resolve({ status: "retired" }) }));
    expect(mocks.load).toHaveBeenCalledWith("active");
    expect(screen.queryByRole("link", { name: "Retired" })).toBeNull();
  });

  it("removes the Client assignment destination when Client Operations is disabled", async () => {
    mocks.loadWorkspaceModuleAccess.mockResolvedValueOnce({ clientOperations: false, directMail: true });
    render(await ServicesPage({ searchParams: Promise.resolve({}) }));
    expect(screen.queryByRole("link", { name: "Assign from Clients" })).toBeNull();
    expect(screen.getByRole("heading", { level: 2, name: "Website Care" })).not.toBeNull();
  });

  it("fails closed for external roles before loading catalog data", async () => {
    arrange("advertiser");
    await expect(ServicesPage({ searchParams: Promise.resolve({}) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.load).not.toHaveBeenCalled();
  });

  it("contains malformed or failed catalog reads", async () => {
    mocks.load.mockRejectedValue(new mocks.QueryError("service definitions"));
    await expect(ServicesPage({ searchParams: Promise.resolve({}) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledTimes(1);
  });
});
