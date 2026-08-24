// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ create: vi.fn(), update: vi.fn(), refresh: vi.fn() }));
vi.mock("@/app/general-sales-opportunity-actions", () => ({ createGeneralSalesOpportunityAction: mocks.create, updateGeneralSalesOpportunityAction: mocks.update }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));
import { GeneralSalesOpportunityWorkspace } from "./general-sales-opportunity-workspace";

const key = `msp1_${"a".repeat(64)}`;
const ownerKey = `msp1_${"b".repeat(64)}`;
const clientKey = `msp1_${"c".repeat(64)}`;
const serviceKey = `msp1_${"d".repeat(64)}`;
const opportunity = { opportunityKey: key, title: "Growth strategy engagement", partyName: "Juniper Dental", stage: "new" as const, ownerName: "Morgan Sales", nextAction: "Review discovery notes", nextActionDueAt: "2026-08-25T14:00:00Z", urgency: "overdue" as const, primaryServiceName: "Growth Strategy", additionalServiceCount: 1, estimatedValueCents: "250000", currency: "USD", canViewValue: true, version: 1 };
const owners = [{ ownerKey, ownerName: "Morgan Sales", effectiveRole: "sales_manager" as const, isCurrentActor: true }];
const clients = [{ clientKey, clientName: "Juniper Dental" }];
const services = [{ serviceKey, serviceName: "Growth Strategy" }];

function view(overrides: Record<string, unknown> = {}) { return render(<GeneralSalesOpportunityWorkspace snapshot={{ opportunities: [opportunity], evaluatedOpportunityCount: 1, isTruncated: false, evaluationComplete: true, ...overrides }} owners={owners} clients={clients} services={services} />); }
function deferred<T>() { let resolve!: (value: T) => void; const promise = new Promise<T>((done) => { resolve = done; }); return { promise, resolve }; }

beforeEach(() => { vi.clearAllMocks(); vi.spyOn(globalThis.crypto, "randomUUID").mockReturnValue("20000000-0000-4000-8000-000000000001"); });
afterEach(() => { cleanup(); vi.restoreAllMocks(); });

describe("general Sales Opportunity workspace", () => {
  it("shows actionable commercial context without rendering opaque identifiers", () => { const { container } = view(); for (const text of ["Opportunity pipeline", "Growth strategy engagement", "Juniper Dental", "Review discovery notes", "Growth Strategy", "USD 250000"]) expect(screen.getAllByText(new RegExp(text, "i")).length).toBeGreaterThan(0); expect(container.textContent).not.toContain(key); expect(container.textContent).not.toContain(ownerKey); });
  it("honors database financial redaction", () => { view({ opportunities: [{ ...opportunity, canViewValue: false, estimatedValueCents: null, currency: null }] }); expect(document.body.textContent).not.toContain("USD 250000"); expect(document.body.textContent).not.toContain("250000 minor units"); });
  it("requires an explicit owner decision when multiple owners are eligible", () => {
    render(<GeneralSalesOpportunityWorkspace snapshot={{ opportunities: [], evaluatedOpportunityCount: 0, isTruncated: false, evaluationComplete: true }} owners={[...owners, { ownerKey: `msp1_${"e".repeat(64)}`, ownerName: "Taylor Seller", effectiveRole: "salesperson", isCurrentActor: false }]} clients={clients} services={services} />);
    expect((screen.getByLabelText("Sales owner") as HTMLSelectElement).value).toBe("");
  });
  it("reports a successful create and resets the captured form after awaiting", async () => {
    mocks.create.mockResolvedValue({ ok: true, opportunity: { opportunityKey: key, stage: "new", version: 1, replayed: false } });
    view({ opportunities: [] });
    fireEvent.change(screen.getByLabelText("Opportunity title"), { target: { value: "Client expansion" } });
    fireEvent.change(screen.getByLabelText("Existing Client (optional)"), { target: { value: clientKey } });
    fireEvent.change(screen.getAllByLabelText("Next action", { selector: "input" })[0], { target: { value: "Run discovery" } });
    fireEvent.change(screen.getAllByLabelText(/Due date and time/)[0], { target: { value: "2026-08-26T15:00" } });
    const button = screen.getByRole("button", { name: "Create Opportunity" });
    await act(async () => { fireEvent.submit(button.closest("form") as HTMLFormElement); });
    expect(screen.getByRole("status").textContent).toBe("Opportunity saved.");
    expect((screen.getByLabelText("Opportunity title") as HTMLInputElement).value).toBe("");
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });
  it("renders terminal history without mutation controls", () => { view({ opportunities: [{ ...opportunity, stage: "won", urgency: "terminal", nextAction: null, nextActionDueAt: null }] }); expect(screen.getByText(/Terminal history is read-only/i)).toBeTruthy(); expect(screen.queryByRole("button", { name: "Advance Opportunity" })).toBeNull(); });
  it("blocks same-tick duplicate stage updates", async () => { const pending = deferred<{ ok: true; opportunity: { opportunityKey: string; stage: "qualified"; version: number; replayed: false } }>(); mocks.update.mockReturnValue(pending.promise); view(); fireEvent.change(screen.getByLabelText("Stage"), { target: { value: "qualified" } }); fireEvent.change(screen.getByLabelText("Owner", { selector: "select" }), { target: { value: ownerKey } }); fireEvent.change(screen.getAllByLabelText("Next action", { selector: "input" })[1], { target: { value: "Prepare proposal" } }); fireEvent.change(screen.getAllByLabelText(/Due date and time/)[1], { target: { value: "2026-08-26T15:00" } }); const button = screen.getByRole("button", { name: "Advance Opportunity" }) as HTMLButtonElement; const form = button.closest("form") as HTMLFormElement; fireEvent.submit(form); fireEvent.submit(form); expect(mocks.update).toHaveBeenCalledOnce(); expect(button.disabled).toBe(true); await act(async () => { pending.resolve({ ok: true, opportunity: { opportunityKey: key, stage: "qualified", version: 2, replayed: false } }); await pending.promise; }); });
  it("distinguishes complete empty and incomplete states", () => { const { rerender } = view({ opportunities: [], evaluatedOpportunityCount: 0 }); expect(screen.getByText(/No general Sales Opportunities need attention/)).toBeTruthy(); rerender(<GeneralSalesOpportunityWorkspace snapshot={{ opportunities: [], evaluatedOpportunityCount: 0, isTruncated: false, evaluationComplete: false }} owners={owners} clients={clients} services={services} />); expect(screen.getByText("Opportunity results are incomplete")).toBeTruthy(); });
});
