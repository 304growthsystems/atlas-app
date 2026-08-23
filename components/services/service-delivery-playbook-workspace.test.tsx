// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { renderToString } from "react-dom/server";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(),
  replace: vi.fn(),
  activate: vi.fn(),
  apply: vi.fn(),
  refresh: vi.fn(),
}));

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));
vi.mock("@/app/service-delivery-playbook-actions", () => ({
  createServiceDeliveryPlaybookDraftAction: mocks.create,
  replaceServiceDeliveryPlaybookDraftAction: mocks.replace,
  activateServiceDeliveryPlaybookVersionAction: mocks.activate,
  applyServiceDeliveryPlaybookAction: mocks.apply,
}));

import { ServiceDeliveryPlaybookWorkspace } from "./service-delivery-playbook-workspace";
import type { ServiceDeliveryPlaybookVersion } from "@/lib/service-delivery-playbooks";

const operationId = "50000000-0000-4000-8000-000000000001";
const playbookKey = `msp1_${"a".repeat(64)}`;
const clientKey = `msp1_${"b".repeat(64)}`;
const ownerKey = `msp1_${"c".repeat(64)}`;

const draft: ServiceDeliveryPlaybookVersion = {
  serviceCode: "website_care",
  playbookKey,
  version: 2,
  state: "draft",
  revision: 4,
  name: "Website Care Delivery",
  description: "Repeatable delivery.",
  obligationTemplates: [{
    familyCode: "monthly_review",
    title: "Monthly review",
    instructions: "Review the delivery evidence.",
    scheduleType: "monthly",
    firstDueOffsetDays: 7,
    completionEvidenceRequired: true,
    responsibleRole: "owner",
    displayOrder: 1,
  }],
  requestTemplates: [],
  canReplace: true,
  canActivate: true,
  createdAt: "2028-01-01T00:00:00.000Z",
  activatedAt: null,
  retiredAt: null,
};

function versionSuccess(overrides: Record<string, unknown> = {}) {
  return { ok: true as const, playbook: {
    serviceCode: "website_care", playbookKey, version: 2, state: "draft" as const,
    revision: 5, name: "Website Care Delivery", description: "Repeatable delivery.",
    obligationTemplateCount: 1, requestTemplateCount: 0, replayed: false,
    ...overrides,
  } };
}

describe("Service Delivery Playbook workspace", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.spyOn(globalThis.crypto, "randomUUID").mockReturnValue(operationId);
    mocks.create.mockResolvedValue(versionSuccess());
    mocks.replace.mockResolvedValue(versionSuccess());
    mocks.activate.mockResolvedValue(versionSuccess({ state: "active", revision: 5 }));
    mocks.apply.mockResolvedValue({ ok: true, application: {
      serviceCode: "website_care", version: 1, clientServiceStatus: "active",
      obligationCount: 1, requestCount: 0, replayed: false,
    } });
  });

  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it("renders a purposeful draft editor without raw UUIDs or operation IDs in markup", () => {
    const { container } = render(<ServiceDeliveryPlaybookWorkspace
      serviceCode="website_care" versions={[draft]} applicationOptions={null}
    />);
    expect(screen.getByRole("heading", { name: "Version 2" })).toBeTruthy();
    expect(screen.getByText(/Completion always requires a nonblank evidence summary/i)).toBeTruthy();
    expect(screen.getByRole("button", { name: "Save draft configuration" })).toBeTruthy();
    expect(container.innerHTML).not.toMatch(/[0-9a-f]{8}-[0-9a-f-]{27}/i);
    expect(container.innerHTML).not.toContain(operationId);
    expect(container.innerHTML).not.toContain(playbookKey);
  });

  it("normalizes, saves exact templates, and locks same-tick duplicate submission", async () => {
    let finish!: (value: unknown) => void;
    mocks.replace.mockReturnValue(new Promise((resolve) => { finish = resolve; }));
    render(<ServiceDeliveryPlaybookWorkspace
      serviceCode="website_care" versions={[draft]} applicationOptions={null}
    />);
    fireEvent.change(screen.getByLabelText("Playbook name"), { target: { value: "  Website \u212B Care  " } });
    fireEvent.change(screen.getByLabelText("Obligation 1 title"), { target: { value: "  Monthly delivery review  " } });
    const form = screen.getByRole("button", { name: "Save draft configuration" }).closest("form")!;
    fireEvent.submit(form);
    fireEvent.submit(form);
    expect(mocks.replace).toHaveBeenCalledTimes(1);
    expect(mocks.replace).toHaveBeenCalledWith({
      serviceCode: "website_care",
      playbookKey,
      expectedRevision: 4,
      operationId,
      name: "Website \u00c5 Care",
      description: "Repeatable delivery.",
      obligationTemplates: [{
        familyCode: "monthly_review",
        title: "Monthly delivery review",
        instructions: "Review the delivery evidence.",
        scheduleType: "monthly",
        firstDueOffsetDays: 7,
        completionEvidenceRequired: true,
        responsibleRole: "owner",
        displayOrder: 1,
      }],
      requestTemplates: [],
    });
    expect((screen.getByRole("button", { name: "Save draft configuration" }) as HTMLButtonElement).disabled).toBe(true);
    finish(versionSuccess());
    await screen.findByText("Draft Playbook saved.");
    expect(mocks.refresh).toHaveBeenCalledOnce();
  });

  it("reuses an operation after a lost response and rotates after changed input", async () => {
    const secondOperationId = "50000000-0000-4000-8000-000000000002";
    vi.spyOn(globalThis.crypto, "randomUUID")
      .mockReturnValueOnce(operationId)
      .mockReturnValueOnce(secondOperationId);
    mocks.replace
      .mockRejectedValueOnce(new Error("response lost"))
      .mockResolvedValueOnce(versionSuccess())
      .mockResolvedValueOnce(versionSuccess({ name: "Changed" }));
    render(<ServiceDeliveryPlaybookWorkspace
      serviceCode="website_care" versions={[draft]} applicationOptions={null}
    />);
    const form = screen.getByRole("button", { name: "Save draft configuration" }).closest("form")!;
    fireEvent.submit(form);
    await screen.findByText(/could not be completed/i);
    fireEvent.submit(form);
    await screen.findByText("Draft Playbook saved.");
    expect(mocks.replace.mock.calls[0][0].operationId).toBe(operationId);
    expect(mocks.replace.mock.calls[1][0].operationId).toBe(operationId);

    fireEvent.change(screen.getByLabelText("Playbook name"), { target: { value: "Changed" } });
    fireEvent.submit(form);
    await waitFor(() => expect(mocks.replace).toHaveBeenCalledTimes(3));
    expect(mocks.replace.mock.calls[2][0].operationId).toBe(secondOperationId);
  });

  it("activates against the rendered revision and gives stale failures a safe message", async () => {
    mocks.activate.mockResolvedValue({ ok: false, code: "SERVICE_PLAYBOOK_STALE_VERSION" });
    render(<ServiceDeliveryPlaybookWorkspace
      serviceCode="website_care" versions={[draft]} applicationOptions={null}
    />);
    fireEvent.click(screen.getByText("Review and activate version 2"));
    fireEvent.click(screen.getByRole("button", { name: "Activate this version" }));
    expect(await screen.findByText(/changed after the page loaded/i)).toBeTruthy();
    expect(mocks.activate).toHaveBeenCalledWith({
      serviceCode: "website_care", playbookKey, expectedRevision: 4, operationId,
    });
  });

  it("keeps controls locked in server markup before hydration", () => {
    const html = renderToString(<ServiceDeliveryPlaybookWorkspace
      serviceCode="website_care" versions={[draft]} applicationOptions={null}
    />);
    expect(html).toMatch(/disabled=""/);
  });

  it("applies an active version using option indexes while keeping opaque keys out of controls", async () => {
    const active = { ...draft, state: "active" as const, canReplace: false, canActivate: false };
    const { container } = render(<ServiceDeliveryPlaybookWorkspace
      serviceCode="website_care"
      versions={[active]}
      applicationOptions={{
        serviceCode: "website_care", version: 2, revision: 4,
        clients: [{ clientKey, name: "Acme Dental" }],
        owners: [{ ownerKey, displayName: "Pat Owner", role: "owner" }],
      }}
    />);
    expect((screen.getByLabelText("Client") as HTMLSelectElement).value).toBe("0");
    expect(container.innerHTML).not.toContain(clientKey);
    expect(container.innerHTML).not.toContain(ownerKey);
    fireEvent.change(screen.getByLabelText("First delivery date"), { target: { value: "2028-02-01" } });
    fireEvent.submit(screen.getByRole("button", { name: "Apply Playbook and launch Service" }).closest("form")!);
    await waitFor(() => expect(mocks.apply).toHaveBeenCalledWith({
      serviceCode: "website_care", playbookKey, expectedRevision: 4,
      clientKey, primaryOwnerKey: ownerKey, firstDueOn: "2028-02-01", operationId,
    }));
  });
});
