import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ load: vi.fn(), owners: vi.fn(), clients: vi.fn(), services: vi.fn(), notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }) }));
vi.mock("server-only", () => ({}));
vi.mock("@/lib/general-sales-opportunities", () => ({ loadGeneralSalesOpportunities: mocks.load, loadGeneralSalesOpportunityOwners: mocks.owners, loadGeneralSalesOpportunityClients: mocks.clients, loadGeneralSalesOpportunityServices: mocks.services }));
vi.mock("@/components/pipeline/general-sales-opportunity-workspace", () => ({ GeneralSalesOpportunityWorkspace: () => <div>Authoritative opportunity workspace</div> }));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));
import SalesOpportunitiesPage from "./page";

beforeEach(() => { vi.clearAllMocks(); mocks.load.mockResolvedValue({ opportunities: [], evaluationComplete: true }); mocks.owners.mockResolvedValue([]); mocks.clients.mockResolvedValue([]); mocks.services.mockResolvedValue([]); });
describe("general Sales Opportunities page", () => {
  it("loads every authoritative selector and stays distinct from Direct Mail", async () => { const html = renderToStaticMarkup(await SalesOpportunitiesPage()); expect(html).toContain("General Opportunities"); expect(html).toContain("Every open deal"); expect(html).toContain("independent from private Direct Mail"); expect(mocks.load).toHaveBeenCalledOnce(); expect(mocks.owners).toHaveBeenCalledOnce(); expect(mocks.clients).toHaveBeenCalledOnce(); expect(mocks.services).toHaveBeenCalledOnce(); });
  it("coarsens projection failures", async () => { mocks.load.mockRejectedValueOnce(new Error("private SQLSTATE")); await expect(SalesOpportunitiesPage()).rejects.toThrow("NEXT_NOT_FOUND"); expect(mocks.notFound).toHaveBeenCalledOnce(); });
});
