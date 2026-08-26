import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const mocks = vi.hoisted(() => ({
  getCurrentContext: vi.fn(),
  loadCurrentManagedServiceContext: vi.fn(),
  loadFinalizedReport: vi.fn(),
  loadFinalizedReports: vi.fn(),
  loadReportingOptions: vi.fn(),
  loadReportPreview: vi.fn(),
  notFound: vi.fn(() => { throw new Error("NEXT_NOT_FOUND"); }),
}));
vi.mock("@/lib/auth", () => ({ getCurrentContext: mocks.getCurrentContext }));
vi.mock("@/lib/managed-service", () => ({
  loadCurrentManagedServiceContext: mocks.loadCurrentManagedServiceContext,
}));
vi.mock("@/lib/client-service-reports", () => ({
  loadFinalizedReport: mocks.loadFinalizedReport,
  loadFinalizedReports: mocks.loadFinalizedReports,
  loadReportingOptions: mocks.loadReportingOptions,
  loadReportPreview: mocks.loadReportPreview,
}));
vi.mock("@/components/clients/client-service-reporting-workspace", () => ({
  ClientServiceReportingWorkspace: ({ reports }: { reports: Array<{ operatorSummary: string }> }) => (
    <div>{reports.map((report) => <p key={report.operatorSummary}>{report.operatorSummary}</p>)}</div>
  ),
}));
vi.mock("next/navigation", () => ({ notFound: mocks.notFound }));

import ClientServiceReportsPage from "./page";

const focusedKey = `msp1_${"a".repeat(64)}`;
const otherKey = `msp1_${"b".repeat(64)}`;

beforeEach(() => {
  vi.clearAllMocks();
  mocks.getCurrentContext.mockResolvedValue({ membership: { role: "owner" }, supabase: {} });
  mocks.loadCurrentManagedServiceContext.mockResolvedValue(null);
  mocks.loadReportingOptions.mockResolvedValue([]);
  mocks.loadReportPreview.mockResolvedValue(null);
  mocks.loadFinalizedReports.mockResolvedValue([
    { snapshotKey: focusedKey, operatorSummary: "Focused report" },
    { snapshotKey: otherKey, operatorSummary: "Other report" },
  ]);
  mocks.loadFinalizedReport.mockImplementation(async (key: string) => (
    key === focusedKey ? { snapshotKey: focusedKey, operatorSummary: "Focused report" } : null
  ));
});

function render(query: Record<string, string | string[] | undefined>) {
  return ClientServiceReportsPage({ searchParams: Promise.resolve(query) });
}

describe("Client Service Reports page", () => {
  it("opens exactly the actor-visible finalized snapshot", async () => {
    const html = renderToStaticMarkup(await render({ report: focusedKey }));
    expect(html).toContain("Focused report");
    expect(html).not.toContain("Other report");
    expect(mocks.loadFinalizedReports).not.toHaveBeenCalled();
  });

  it.each([`msp1_${"c".repeat(64)}`, "not-an-opaque-key"])(
    "fails closed for stale or malformed report focus %s",
    async (report) => {
      await expect(render({ report })).rejects.toThrow("NEXT_NOT_FOUND");
    },
  );

  it("rejects an ambiguous repeated report focus", async () => {
    await expect(render({ report: [focusedKey, otherKey] })).rejects
      .toThrow("NEXT_NOT_FOUND");
  });

  it("rejects mixed focused-report and preview modes", async () => {
    await expect(render({ report: focusedKey, service: focusedKey, start: "2028-01-01",
      end: "2028-01-31" })).rejects.toThrow("NEXT_NOT_FOUND");
  });

  it("retains bounded report history when no focus is supplied", async () => {
    const html = renderToStaticMarkup(await render({}));
    expect(html).toContain("Focused report");
    expect(html).toContain("Other report");
  });

  it("allows provider reporting without Sales or Service Delivery scope so omissions remain visible", async () => {
    mocks.loadCurrentManagedServiceContext.mockResolvedValue({
      scopes: ["reporting", "client_core", "client_requests"],
    });
    await expect(render({})).resolves.toBeTruthy();
    expect(mocks.loadReportingOptions).toHaveBeenCalledOnce();
    expect(mocks.loadFinalizedReports).toHaveBeenCalledOnce();
  });

  it.each(["reporting", "client_core", "client_requests"])(
    "fails closed when provider context lacks required %s scope",
    async (missingScope) => {
      mocks.loadCurrentManagedServiceContext.mockResolvedValue({
        scopes: ["reporting", "client_core", "client_requests"]
          .filter((scope) => scope !== missingScope),
      });
      await expect(render({})).rejects.toThrow("NEXT_NOT_FOUND");
      expect(mocks.loadFinalizedReports).not.toHaveBeenCalled();
    },
  );

  it("preserves direct Client owner and administrator access", async () => {
    await expect(render({})).resolves.toBeTruthy();
    mocks.getCurrentContext.mockResolvedValue({
      membership: { role: "administrator" }, supabase: {},
    });
    await expect(render({})).resolves.toBeTruthy();
  });

  it("fails closed for a direct Client role outside owner and administrator", async () => {
    mocks.getCurrentContext.mockResolvedValue({
      membership: { role: "member" }, supabase: {},
    });
    await expect(render({})).rejects.toThrow("NEXT_NOT_FOUND");
    expect(mocks.loadFinalizedReports).not.toHaveBeenCalled();
  });
});
