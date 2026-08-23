// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  context: vi.fn(),
  access: vi.fn(),
  load: vi.fn(),
  loadOptions: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
  QueryError: class QueryError extends Error {},
}));

vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.context }));
vi.mock("@/lib/module-entitlements", () => ({ loadWorkspaceModuleAccess: mocks.access }));
vi.mock("@/lib/query", () => ({ ApplicationQueryError: mocks.QueryError }));
vi.mock("@/lib/service-delivery-playbooks", () => ({
  loadServiceDeliveryPlaybooks: mocks.load,
  loadPlaybookApplicationOptions: mocks.loadOptions,
}));
vi.mock("@/components/services/service-delivery-playbook-workspace", () => ({
  ServiceDeliveryPlaybookWorkspace: ({ versions, applicationOptions }: {
    versions: unknown[]; applicationOptions: unknown;
  }) => <div data-testid="workspace">{versions.length}:{applicationOptions ? "options" : "no-options"}</div>,
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ServiceDeliveryPlaybooksPage from "./page";

const playbookKey = `msp1_${"a".repeat(64)}`;
const draft = {
  serviceCode: "website_care", playbookKey, version: 1, state: "draft",
  revision: 1, name: "Delivery", description: null,
  obligationTemplates: [], requestTemplates: [], canReplace: true, canActivate: true,
  createdAt: "2028-01-01T00:00:00.000Z", activatedAt: null, retiredAt: null,
};

describe("Service Delivery Playbook page", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.context.mockResolvedValue({ membership: { role: "owner" } });
    mocks.access.mockResolvedValue({ clientOperations: true });
    mocks.load.mockResolvedValue([draft]);
    mocks.loadOptions.mockResolvedValue(null);
  });

  afterEach(() => cleanup());

  it("renders authorized draft management without loading application options", async () => {
    render(await ServiceDeliveryPlaybooksPage({
      params: Promise.resolve({ serviceCode: "website_care" }),
    }));
    expect(mocks.load).toHaveBeenCalledWith("website_care");
    expect(mocks.loadOptions).not.toHaveBeenCalled();
    expect(screen.getByRole("heading", { level: 1, name: "Service Delivery Playbook" })).toBeTruthy();
    expect(screen.getByTestId("workspace").textContent).toBe("1:no-options");
  });

  it("loads version-bound options only for the active version", async () => {
    const active = { ...draft, state: "active", revision: 3, canReplace: false, canActivate: false };
    mocks.load.mockResolvedValue([active]);
    mocks.loadOptions.mockResolvedValue({
      serviceCode: "website_care", version: 1, revision: 3, clients: [], owners: [],
    });
    render(await ServiceDeliveryPlaybooksPage({
      params: Promise.resolve({ serviceCode: "website_care" }),
    }));
    expect(mocks.loadOptions).toHaveBeenCalledWith("website_care", playbookKey);
    expect(screen.getByTestId("workspace").textContent).toBe("1:options");
  });

  it.each(["administrator", "owner"])("allows the %s management role", async (role) => {
    mocks.context.mockResolvedValue({ membership: { role } });
    await expect(ServiceDeliveryPlaybooksPage({
      params: Promise.resolve({ serviceCode: "website_care" }),
    })).resolves.toBeTruthy();
  });

  it.each([
    ["advertiser", true, "website_care"],
    ["sales_manager", true, "website_care"],
    ["owner", false, "website_care"],
    ["owner", true, "Website-Care"],
  ])("fails closed before Playbook reads for role/access/code %#", async (role, enabled, serviceCode) => {
    mocks.context.mockResolvedValue({ membership: { role } });
    mocks.access.mockResolvedValue({ clientOperations: enabled });
    await expect(ServiceDeliveryPlaybooksPage({ params: Promise.resolve({ serviceCode }) }))
      .rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.load).not.toHaveBeenCalled();
  });

  it("contains failed reads and stale option/version combinations", async () => {
    mocks.load.mockRejectedValueOnce(new mocks.QueryError("private detail"));
    await expect(ServiceDeliveryPlaybooksPage({
      params: Promise.resolve({ serviceCode: "website_care" }),
    })).rejects.toThrow("NEXT_NOT_FOUND");

    const active = { ...draft, state: "active", revision: 3, canReplace: false, canActivate: false };
    mocks.load.mockResolvedValueOnce([active]);
    mocks.loadOptions.mockResolvedValueOnce({
      serviceCode: "website_care", version: 1, revision: 2, clients: [], owners: [],
    });
    await expect(ServiceDeliveryPlaybooksPage({
      params: Promise.resolve({ serviceCode: "website_care" }),
    })).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.notFound).toHaveBeenCalledTimes(2);
  });
});
