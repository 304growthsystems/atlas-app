// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(),
  update: vi.fn(),
  activate: vi.fn(),
  retire: vi.fn(),
  refresh: vi.fn(),
  uuid: vi.fn(),
}));
vi.mock("@/app/service-obligation-actions", () => ({
  createServiceObligationAction: mocks.create,
  updateServiceObligationAction: mocks.update,
  activateServiceObligationAction: mocks.activate,
  retireServiceObligationAction: mocks.retire,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));

import {
  CreateServiceObligationControl,
  ServiceObligationControls,
} from "./service-obligation-controls";

const serviceId = "43000000-0000-4000-8000-000000000001";
const obligationId = "45000000-0000-4000-8000-000000000001";
const operationOne = "50000000-0000-4000-8000-000000000001";
const operationTwo = "50000000-0000-4000-8000-000000000002";
const success = { ok: true, serviceObligation: { serviceObligationId: obligationId } };

function obligation(status: "draft" | "active" | "retired") {
  return {
    serviceObligationId: obligationId,
    code: "monthly_review",
    title: "Monthly Review",
    description: "Review the site.",
    status,
    scheduleType: "monthly" as const,
    anchorOn: "2028-01-31",
    nextDueOn: status === "retired" ? null : "2028-02-29",
    createdAt: "2028-01-01T00:00:00.000Z",
    updatedAt: "2028-01-01T00:00:00.000Z",
    canEdit: status !== "retired",
    canActivate: status === "draft",
    canRetire: status !== "retired",
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.uuid.mockReset();
  mocks.uuid.mockReturnValueOnce(operationOne).mockReturnValue(operationTwo);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.uuid);
  mocks.create.mockResolvedValue(success);
  mocks.update.mockResolvedValue(success);
  mocks.activate.mockResolvedValue(success);
  mocks.retire.mockResolvedValue(success);
});
afterEach(() => { vi.restoreAllMocks(); cleanup(); });

async function openCreate() {
  const user = userEvent.setup();
  render(<CreateServiceObligationControl clientServiceId={serviceId} />);
  await user.click(screen.getByText("New Obligation"));
  return user;
}

describe("Service Obligation controls", () => {
  it.each([
    ["one_time", "One time"],
    ["weekly", "Weekly"],
    ["monthly", "Monthly"],
  ] as const)("creates a Draft with the %s schedule", async (scheduleType, label) => {
    const user = await openCreate();
    await user.type(screen.getByLabelText(/Stable code/), `${scheduleType}_review`);
    await user.type(screen.getByLabelText("Title"), `${label} Review`);
    await user.selectOptions(screen.getByLabelText("Schedule"), scheduleType);
    fireEvent.change(screen.getByLabelText("Anchor business date"), { target: { value: "2028-01-31" } });
    await user.click(screen.getByRole("button", { name: "Create Draft Obligation" }));
    expect(mocks.create).toHaveBeenCalledWith({
      operationId: operationOne,
      clientServiceId: serviceId,
      code: `${scheduleType}_review`,
      title: `${label} Review`,
      description: null,
      scheduleType,
      anchorOn: "2028-01-31",
    });
  });

  it("edits all mutable Draft schedule fields", async () => {
    const user = userEvent.setup();
    render(<ServiceObligationControls obligation={obligation("draft")} />);
    await user.click(screen.getByText("Edit Obligation"));
    await user.clear(screen.getByLabelText("Title"));
    await user.type(screen.getByLabelText("Title"), "Weekly Review");
    await user.selectOptions(screen.getByLabelText("Schedule"), "weekly");
    fireEvent.change(screen.getByLabelText("Anchor business date"), { target: { value: "2028-02-01" } });
    await user.click(screen.getByRole("button", { name: "Save Obligation" }));
    expect(mocks.update).toHaveBeenCalledWith(expect.objectContaining({
      operationId: operationOne,
      serviceObligationId: obligationId,
      title: "Weekly Review",
      scheduleType: "weekly",
      anchorOn: "2028-02-01",
    }));
  });

  it("keeps an Active schedule disabled while allowing definition edits", async () => {
    const user = userEvent.setup();
    render(<ServiceObligationControls obligation={obligation("active")} />);
    await user.click(screen.getByText("Edit Obligation"));
    expect((screen.getByLabelText("Schedule") as HTMLSelectElement).disabled).toBe(true);
    expect((screen.getByLabelText("Anchor business date") as HTMLInputElement).disabled).toBe(true);
    await user.click(screen.getByRole("button", { name: "Save Obligation" }));
    expect(mocks.update).toHaveBeenCalledWith(expect.objectContaining({
      scheduleType: "monthly",
      anchorOn: "2028-01-31",
    }));
  });

  it.each([
    ["draft", "Activate Obligation", "activate"],
    ["draft", "Retire Obligation", "retire"],
    ["active", "Retire Obligation", "retire"],
  ] as const)("supports %s lifecycle action %s", async (status, label, action) => {
    const user = userEvent.setup();
    render(<ServiceObligationControls obligation={obligation(status)} />);
    await user.click(screen.getByRole("button", { name: label }));
    expect(mocks[action]).toHaveBeenCalledWith({ operationId: operationOne, serviceObligationId: obligationId });
  });

  it("hides terminal retirement from the guided activation surface", () => {
    render(<ServiceObligationControls obligation={obligation("draft")} activationOnly />);
    expect(screen.getByRole("button", { name: "Activate Obligation" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Retire Obligation" })).toBeNull();
  });

  it("renders Retired as terminal with no controls", () => {
    const { container } = render(<ServiceObligationControls obligation={obligation("retired")} />);
    expect(container.innerHTML).toBe("");
  });

  it("surfaces a parent lifecycle blocker without backend details", async () => {
    mocks.activate.mockResolvedValue({ ok: false, code: "SERVICE_OBLIGATION_PARENT_INVALID_STATE" });
    const user = userEvent.setup();
    const { container } = render(<ServiceObligationControls obligation={obligation("draft")} />);
    await user.click(screen.getByRole("button", { name: "Activate Obligation" }));
    expect(await screen.findByText(/parent Client and Client Service lifecycle/)).toBeTruthy();
    expect(container.textContent).not.toMatch(/sqlstate|organization_id|operationId/i);
  });

  it("reuses an operation ID after failure and resets it after success", async () => {
    mocks.create
      .mockResolvedValueOnce({ ok: false, code: "SERVICE_OBLIGATION_COMMAND_FAILED" })
      .mockResolvedValueOnce(success)
      .mockResolvedValueOnce(success);
    const user = await openCreate();
    await user.type(screen.getByLabelText(/Stable code/), "weekly_review");
    await user.type(screen.getByLabelText("Title"), "Weekly Review");
    fireEvent.change(screen.getByLabelText("Anchor business date"), { target: { value: "2028-01-01" } });
    const submit = screen.getByRole("button", { name: "Create Draft Obligation" });
    await user.click(submit);
    await user.click(submit);
    await screen.findByText("Saved successfully.");
    await user.click(submit);
    expect(mocks.create.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationOne, operationOne, operationTwo,
    ]);
  });

  it("prevents same-tick duplicate lifecycle submissions", async () => {
    let resolve!: (value: typeof success) => void;
    mocks.retire.mockReturnValue(new Promise((done) => { resolve = done; }));
    render(<ServiceObligationControls obligation={obligation("active")} />);
    const button = screen.getByRole("button", { name: "Retire Obligation" });
    await act(async () => { fireEvent.click(button); fireEvent.click(button); });
    expect(mocks.retire).toHaveBeenCalledOnce();
    resolve(success);
    await screen.findByText("Saved successfully.");
  });

  it("uses accessible labels and responsive field layout without putting IDs in the DOM", async () => {
    const user = await openCreate();
    expect(screen.getByLabelText("Title")).toBeTruthy();
    expect(screen.getByLabelText("Schedule")).toBeTruthy();
    expect(document.querySelector(".sm\\:grid-cols-2")).toBeTruthy();
    expect(document.body.textContent).not.toContain(serviceId);
    expect(document.body.innerHTML).not.toContain(operationOne);
    await user.click(screen.getByText("New Obligation"));
  });
});
