// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import type { GeneralSalesOpportunityOwner } from "@/lib/general-sales-opportunities";

const mocks = vi.hoisted(() => ({
  create: vi.fn(), attempt: vi.fn(), convert: vi.fn(), refresh: vi.fn(),
}));
vi.mock("@/app/managed-lead-actions", () => ({
  convertManagedLeadToOpportunityAction: mocks.convert,
  createManagedLeadAction: mocks.create,
  recordManagedLeadAttemptAction: mocks.attempt,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));

import { ManagedLeadWorkspace } from "./managed-lead-workspace";

const leadKey = `msp1_${"a".repeat(64)}`;
const assigneeKey = `msp1_${"b".repeat(64)}`;
const ownerKey = `msp1_${"c".repeat(64)}`;
const secondOwnerKey = `msp1_${"d".repeat(64)}`;
const serviceKey = `msp1_${"e".repeat(64)}`;
const opportunityKey = `msp1_${"f".repeat(64)}`;
const operationId = "20000000-0000-4000-8000-000000000001";
const lead = {
  leadKey,
  businessName: "Atlas Dental",
  contactName: "Morgan Lee",
  contactEmail: "morgan@example.com",
  contactPhone: null,
  sourceLabel: "Referral",
  contextNote: "Asked about ongoing website support.",
  stage: "new" as const,
  assignedOperatorName: "Pat Operator",
  nextFollowUpOn: "2026-08-25",
  version: 1,
  contactAttemptCount: 0,
  lastContactAttemptAt: null,
  urgency: "overdue" as const,
};
const assignees = [{
  assigneeKey, assigneeName: "Pat Operator",
  effectiveRole: "salesperson" as const, isCurrentActor: true,
}];
const conversionOwners: GeneralSalesOpportunityOwner[] = [{
  ownerKey, ownerName: "Alex Owner",
  effectiveRole: "sales_manager" as const, isCurrentActor: false,
}];
const conversionServices = [{ serviceKey, serviceName: "Website Care" }];

function renderWorkspace(overrides: Record<string, unknown> = {}, owners = conversionOwners) {
  return render(<ManagedLeadWorkspace assignees={assignees}
    conversionOwners={owners} conversionServices={conversionServices} snapshot={{
    leads: [lead], evaluatedLeadCount: 1,
    isTruncated: false, evaluationComplete: true, ...overrides,
  }} />);
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((done) => { resolve = done; });
  return { promise, resolve };
}

beforeEach(() => {
  vi.clearAllMocks();
  vi.spyOn(globalThis.crypto, "randomUUID").mockReturnValue(operationId);
});
afterEach(() => { cleanup(); vi.restoreAllMocks(); });

describe("managed lead workspace", () => {
  it("renders safe lead context, explicit ownership, urgency, and no internal identifiers", () => {
    const { container } = renderWorkspace();
    for (const text of [
      "Managed follow-up queue", "Atlas Dental", "Morgan Lee", "Pat Operator",
      "overdue", "Record contact attempt", "Client Organization timezone",
    ]) expect(screen.getAllByText(new RegExp(text, "i")).length).toBeGreaterThan(0);
    expect(container.textContent).not.toContain(leadKey);
    expect(container.textContent).not.toContain(operationId);
    expect(container.textContent).not.toMatch(/organization_id|membership_id|assignment_id/i);
    expect(screen.getByRole("link", { name: "Open lead detail" }).getAttribute("href"))
      .toBe(`/managed-leads/${leadKey}`);
  });

  it("submits normalized intake with an explicit opaque assignee", async () => {
    mocks.create.mockResolvedValue({
      ok: true, lead: { leadKey, stage: "new", version: 1, replayed: false },
    });
    renderWorkspace();
    const form = screen.getByRole("button", { name: "Add lead" }).closest("form") as HTMLFormElement;
    fireEvent.change(screen.getByLabelText("Business name"), { target: { value: "  New Dental  " } });
    fireEvent.change(screen.getByLabelText("Contact name"), { target: { value: "  Taylor Kim  " } });
    fireEvent.change(screen.getByLabelText("Email"), { target: { value: "TAYLOR@EXAMPLE.COM" } });
    fireEvent.change(screen.getByLabelText("Lead source"), { target: { value: "  Referral  " } });
    fireEvent.change(screen.getByLabelText("First follow-up date"), { target: { value: "2026-08-27" } });
    fireEvent.submit(form);
    await screen.findByText("Lead added.");
    expect(mocks.create).toHaveBeenCalledWith({
      assigneeKey,
      businessName: "New Dental",
      contactName: "Taylor Kim",
      contactEmail: "TAYLOR@EXAMPLE.COM",
      contactPhone: null,
      sourceLabel: "Referral",
      contextNote: null,
      nextFollowUpOn: "2026-08-27",
      operationId,
    });
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });

  it("records immutable attempt evidence and keeps the loaded version", async () => {
    mocks.attempt.mockResolvedValue({
      ok: true,
      lead: { leadKey, stage: "follow_up", version: 2, replayed: false },
    });
    renderWorkspace();
    const form = screen.getByRole("button", { name: "Record contact attempt" })
      .closest("form") as HTMLFormElement;
    fireEvent.change(screen.getByLabelText("Next follow-up date", { selector: "input" }), {
      target: { value: "2026-08-28" },
    });
    fireEvent.change(screen.getByLabelText("Attempt summary"), {
      target: { value: "  Sent the service outline.  " },
    });
    fireEvent.submit(form);
    await screen.findByText("Contact attempt recorded.");
    expect(mocks.attempt).toHaveBeenCalledWith({
      leadKey,
      channel: "email",
      outcome: "email_sent",
      summary: "Sent the service outline.",
      resultingStage: "follow_up",
      nextFollowUpOn: "2026-08-28",
      expectedVersion: 1,
      operationId,
    });
  });

  it("blocks same-tick double submission while contact evidence is pending", async () => {
    const pending = deferred<{
      ok: true; lead: { leadKey: string; stage: "follow_up"; version: number; replayed: false };
    }>();
    mocks.attempt.mockReturnValue(pending.promise);
    const user = userEvent.setup();
    renderWorkspace();
    const button = screen.getByRole("button", { name: "Record contact attempt" });
    const form = button.closest("form") as HTMLFormElement;
    fireEvent.change(screen.getByLabelText("Next follow-up date", { selector: "input" }), {
      target: { value: "2026-08-28" },
    });
    fireEvent.change(screen.getByLabelText("Attempt summary"), {
      target: { value: "Sent the service outline." },
    });
    button.focus();
    await user.keyboard("{Enter}");
    fireEvent.submit(form);
    fireEvent.click(button);
    expect(mocks.attempt).toHaveBeenCalledOnce();
    expect((button as HTMLButtonElement).disabled).toBe(true);
    await act(async () => {
      pending.resolve({
        ok: true,
        lead: { leadKey, stage: "follow_up", version: 2, replayed: false },
      });
      await pending.promise;
    });
  });

  it("shows stale errors without leaking thrown details and preserves retry identity", async () => {
    mocks.attempt
      .mockResolvedValueOnce({ ok: false, code: "MANAGED_LEAD_STALE_VERSION" })
      .mockRejectedValueOnce(new Error("private SQLSTATE and operation_id"));
    renderWorkspace();
    const form = screen.getByRole("button", { name: "Record contact attempt" })
      .closest("form") as HTMLFormElement;
    fireEvent.change(screen.getByLabelText("Next follow-up date", { selector: "input" }), {
      target: { value: "2026-08-28" },
    });
    fireEvent.change(screen.getByLabelText("Attempt summary"), {
      target: { value: "Sent the service outline." },
    });
    fireEvent.submit(form);
    await screen.findByText(/changed after it loaded/i);
    fireEvent.submit(form);
    await screen.findByText(/result could not be verified/i);
    expect(document.body.textContent).not.toMatch(/SQLSTATE|operation_id/);
    expect(globalThis.crypto.randomUUID).toHaveBeenCalledOnce();
  });

  it("distinguishes complete empty and incomplete queue semantics", () => {
    const { rerender } = render(<ManagedLeadWorkspace assignees={assignees}
      conversionOwners={conversionOwners} conversionServices={conversionServices} snapshot={{
      leads: [], evaluatedLeadCount: 0, isTruncated: false, evaluationComplete: true,
    }} />);
    expect(screen.getByText(/No managed leads are recorded/)).toBeTruthy();
    rerender(<ManagedLeadWorkspace assignees={assignees}
      conversionOwners={conversionOwners} conversionServices={conversionServices} snapshot={{
      leads: [], evaluatedLeadCount: 0, isTruncated: false, evaluationComplete: false,
    }} />);
    expect(screen.getByText("Lead results are incomplete")).toBeTruthy();
    expect(screen.getByText(/completeness is not confirmed/)).toBeTruthy();
  });

  it("offers qualified conversion with sole-owner preselection and keeps closed-won attempts", () => {
    renderWorkspace({ leads: [{ ...lead, stage: "qualified", version: 2 }] });
    expect(screen.getByRole("heading", { name: "Convert qualified Lead" })).toBeTruthy();
    expect((screen.getByLabelText("Opportunity owner") as HTMLSelectElement).value).toBe(ownerKey);
    expect(screen.getByLabelText("Opportunity next action")).toBeTruthy();
    expect(screen.getByLabelText("Opportunity due date and time (UTC)")).toBeTruthy();
    expect(screen.getByLabelText("Estimated value (minor units)")).toBeTruthy();
    expect(screen.getByLabelText("Currency")).toBeTruthy();
    expect(screen.getByLabelText("Primary Service interest (optional)")).toBeTruthy();
    expect(screen.getByLabelText("Additional Service interests")).toBeTruthy();
    expect(screen.getByRole("option", { name: "Closed won" })).toBeTruthy();
  });

  it("requires explicit Opportunity owner selection when multiple are eligible", () => {
    renderWorkspace({ leads: [{ ...lead, stage: "qualified", version: 2 }] }, [
      ...conversionOwners,
      {
        ownerKey: secondOwnerKey, ownerName: "Taylor Seller",
        effectiveRole: "salesperson" as const, isCurrentActor: true,
      },
    ]);
    expect((screen.getByLabelText("Opportunity owner") as HTMLSelectElement).value).toBe("");
  });

  it("converts a qualified Lead with normalized prospect sales context", async () => {
    mocks.convert.mockResolvedValue({
      ok: true,
      conversion: {
        leadKey, leadStage: "converted", leadVersion: 3,
        opportunityKey, opportunityStage: "new", opportunityVersion: 1,
        replayed: false,
      },
    });
    const { container } = renderWorkspace({
      leads: [{ ...lead, stage: "qualified", version: 2 }],
    });
    fireEvent.change(screen.getByLabelText("Opportunity next action"), {
      target: { value: "  Review the proposal.  " },
    });
    fireEvent.change(screen.getByLabelText("Opportunity due date and time (UTC)"), {
      target: { value: "2026-08-28T14:00" },
    });
    fireEvent.change(screen.getByLabelText("Primary Service interest (optional)"), {
      target: { value: serviceKey },
    });
    fireEvent.change(screen.getByLabelText("Estimated value (minor units)"), {
      target: { value: "250000" },
    });
    fireEvent.change(screen.getByLabelText("Currency"), { target: { value: "USD" } });
    fireEvent.click(screen.getByRole("button", { name: "Convert to Opportunity" }));

    await screen.findByText("Lead converted.");
    expect(mocks.convert).toHaveBeenCalledWith({
      leadKey,
      operationId,
      expectedVersion: 2,
      ownerKey,
      nextAction: "Review the proposal.",
      nextActionDueAt: "2026-08-28T14:00:00.000Z",
      estimatedValueCents: "250000",
      currency: "USD",
      primaryServiceKey: serviceKey,
      additionalServiceKeys: [],
    });
    expect(screen.getByRole("link", { name: "Open Sales Opportunities" })
      .getAttribute("href")).toBe("/sales-opportunities");
    expect(container.textContent).not.toContain(opportunityKey);
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });

  it("blocks same-tick conversion submissions and preserves retry identity after ambiguity", async () => {
    const pending = deferred<{
      ok: false; code: "MANAGED_LEAD_COMMAND_FAILED";
    }>();
    mocks.convert.mockReturnValueOnce(pending.promise)
      .mockRejectedValueOnce(new Error("private SQLSTATE and operation_id"));
    renderWorkspace({ leads: [{ ...lead, stage: "qualified", version: 2 }] });
    fireEvent.change(screen.getByLabelText("Opportunity next action"), {
      target: { value: "Review the proposal." },
    });
    fireEvent.change(screen.getByLabelText("Opportunity due date and time (UTC)"), {
      target: { value: "2026-08-28T14:00" },
    });
    const button = screen.getByRole("button", { name: "Convert to Opportunity" });
    const form = button.closest("form") as HTMLFormElement;
    fireEvent.submit(form);
    fireEvent.submit(form);
    fireEvent.click(button);
    expect(mocks.convert).toHaveBeenCalledOnce();
    expect((button as HTMLButtonElement).disabled).toBe(true);

    await act(async () => {
      pending.resolve({ ok: false, code: "MANAGED_LEAD_COMMAND_FAILED" });
      await pending.promise;
    });
    await screen.findByText(/could not be completed safely/i);
    fireEvent.submit(form);
    await screen.findByText(/result could not be verified/i);
    expect(globalThis.crypto.randomUUID).toHaveBeenCalledOnce();
    expect(document.body.textContent).not.toMatch(/SQLSTATE|operation_id/);
  });

  it("renders converted Leads as terminal with a Sales destination", () => {
    renderWorkspace({
      leads: [{
        ...lead, stage: "converted", version: 3,
        nextFollowUpOn: null, urgency: "closed",
      }],
    });
    expect(screen.getByText(/contact evidence is read-only/i)).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Convert to Opportunity" })).toBeNull();
    expect(screen.getByRole("link", { name: "Open Sales Opportunities" })
      .getAttribute("href")).toBe("/sales-opportunities");
  });
});
