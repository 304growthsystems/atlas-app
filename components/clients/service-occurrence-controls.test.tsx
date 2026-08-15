// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  materialize: vi.fn(),
  satisfy: vi.fn(),
  waive: vi.fn(),
  refresh: vi.fn(),
  uuid: vi.fn(),
}));
vi.mock("@/app/service-obligation-occurrence-actions", () => ({
  materializeServiceObligationOccurrencesAction: mocks.materialize,
  satisfyServiceObligationOccurrenceAction: mocks.satisfy,
  waiveServiceObligationOccurrenceAction: mocks.waive,
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: mocks.refresh }) }));

import {
  MaterializeServiceOccurrencesControl,
  ServiceOccurrenceResolutionControls,
} from "./service-occurrence-controls";

const obligationId = "45000000-0000-4000-8000-000000000001";
const occurrenceId = "46000000-0000-4000-8000-000000000001";
const operationOne = "50000000-0000-4000-8000-000000000001";
const operationTwo = "50000000-0000-4000-8000-000000000002";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.uuid.mockReset();
  mocks.uuid.mockReturnValueOnce(operationOne).mockReturnValue(operationTwo);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.uuid);
  mocks.materialize.mockResolvedValue({ ok: true, materialization: { createdCount: 1, hasMore: false } });
  mocks.satisfy.mockResolvedValue({ ok: true, resolution: { status: "satisfied" } });
  mocks.waive.mockResolvedValue({ ok: true, resolution: { status: "waived" } });
});
afterEach(() => { vi.restoreAllMocks(); cleanup(); });

describe("Service occurrence controls", () => {
  it("materializes exactly once and reports has_more without automatic looping", async () => {
    mocks.materialize.mockResolvedValue({ ok: true, materialization: { createdCount: 100, hasMore: true } });
    const user = userEvent.setup();
    render(<MaterializeServiceOccurrencesControl serviceObligationId={obligationId} />);
    await user.click(screen.getByRole("button", { name: "Materialize due occurrences" }));
    expect(mocks.materialize).toHaveBeenCalledOnce();
    expect(mocks.materialize).toHaveBeenCalledWith({
      operationId: operationOne,
      serviceObligationId: obligationId,
      limit: 100,
    });
    expect(await screen.findByText(/More eligible occurrences remain/)).toBeTruthy();
  });

  it("reports the zero-created materialization result", async () => {
    mocks.materialize.mockResolvedValue({ ok: true, materialization: { createdCount: 0, hasMore: false } });
    const user = userEvent.setup();
    render(<MaterializeServiceOccurrencesControl serviceObligationId={obligationId} />);
    await user.click(screen.getByRole("button", { name: "Materialize due occurrences" }));
    expect(await screen.findByText(/No occurrences were created/)).toBeTruthy();
    expect(screen.getByText(/No additional eligible occurrences remain/)).toBeTruthy();
  });

  it("requires another deliberate click and a new operation ID for the next batch", async () => {
    const user = userEvent.setup();
    render(<MaterializeServiceOccurrencesControl serviceObligationId={obligationId} />);
    const button = screen.getByRole("button", { name: "Materialize due occurrences" });
    await user.click(button);
    await user.click(button);
    expect(mocks.materialize.mock.calls.map((call) => call[0].operationId)).toEqual([operationOne, operationTwo]);
  });

  it("reuses a materialization operation ID after a failed attempt", async () => {
    mocks.materialize
      .mockResolvedValueOnce({ ok: false, code: "SERVICE_OCCURRENCE_COMMAND_FAILED" })
      .mockResolvedValueOnce({ ok: true, materialization: { createdCount: 1, hasMore: false } });
    const user = userEvent.setup();
    render(<MaterializeServiceOccurrencesControl serviceObligationId={obligationId} />);
    const button = screen.getByRole("button", { name: "Materialize due occurrences" });
    await user.click(button);
    await screen.findByText(/could not be completed/);
    await user.click(button);
    await screen.findByText(/1 occurrence created/);
    expect(mocks.materialize.mock.calls.map((call) => call[0].operationId)).toEqual([operationOne, operationOne]);
  });

  it("prevents same-tick duplicate materialization", async () => {
    let resolve!: (value: unknown) => void;
    mocks.materialize.mockReturnValue(new Promise((done) => { resolve = done; }));
    render(<MaterializeServiceOccurrencesControl serviceObligationId={obligationId} />);
    const button = screen.getByRole("button", { name: "Materialize due occurrences" });
    await act(async () => { fireEvent.click(button); fireEvent.click(button); });
    expect(mocks.materialize).toHaveBeenCalledOnce();
    resolve({ ok: true, materialization: { createdCount: 0, hasMore: false } });
    await screen.findByText(/No occurrences were created/);
  });

  it("satisfies an Open occurrence with a required summary", async () => {
    const user = userEvent.setup();
    render(<ServiceOccurrenceResolutionControls occurrenceId={occurrenceId} />);
    await user.click(screen.getByText("Satisfy occurrence"));
    await user.type(screen.getByLabelText("Completion summary"), "  Completed manually.  ");
    await user.click(screen.getByRole("button", { name: "Confirm satisfied" }));
    expect(mocks.satisfy).toHaveBeenCalledWith({ operationId: operationOne, occurrenceId, summary: "Completed manually." });
    expect(await screen.findByText("Occurrence satisfied.")).toBeTruthy();
  });

  it("waives an Open occurrence with a required reason", async () => {
    const user = userEvent.setup();
    render(<ServiceOccurrenceResolutionControls occurrenceId={occurrenceId} />);
    await user.click(screen.getByText("Waive occurrence"));
    await user.click(screen.getByRole("button", { name: "Confirm waiver" }));
    expect(mocks.waive).not.toHaveBeenCalled();
    expect(await screen.findByText("Enter a waiver reason.")).toBeTruthy();
    await user.type(screen.getByLabelText("Waiver reason"), "No longer required.");
    await user.click(screen.getByRole("button", { name: "Confirm waiver" }));
    expect(mocks.waive).toHaveBeenCalledWith({ operationId: operationOne, occurrenceId, summary: "No longer required." });
  });

  it("makes terminal resolution behavior immutable in the current UI", async () => {
    const user = userEvent.setup();
    render(<ServiceOccurrenceResolutionControls occurrenceId={occurrenceId} />);
    await user.click(screen.getByText("Satisfy occurrence"));
    await user.type(screen.getByLabelText("Completion summary"), "Done.");
    await user.click(screen.getByRole("button", { name: "Confirm satisfied" }));
    expect((screen.getByRole("button", { name: "Confirm satisfied" }) as HTMLButtonElement).disabled).toBe(true);
    await user.click(screen.getByText("Waive occurrence"));
    expect((screen.getByRole("button", { name: "Confirm waiver" }) as HTMLButtonElement).disabled).toBe(true);
    expect(mocks.waive).not.toHaveBeenCalled();
  });

  it("prevents a same-tick satisfy/waive race", async () => {
    let resolve!: (value: unknown) => void;
    mocks.satisfy.mockReturnValue(new Promise((done) => { resolve = done; }));
    render(<ServiceOccurrenceResolutionControls occurrenceId={occurrenceId} />);
    fireEvent.click(screen.getByText("Satisfy occurrence"));
    fireEvent.click(screen.getByText("Waive occurrence"));
    fireEvent.change(screen.getByLabelText("Completion summary"), { target: { value: "Done." } });
    fireEvent.change(screen.getByLabelText("Waiver reason"), { target: { value: "Excused." } });
    const satisfyForm = screen.getByRole("button", { name: "Confirm satisfied" }).closest("form") as HTMLFormElement;
    const waiveForm = screen.getByRole("button", { name: "Confirm waiver" }).closest("form") as HTMLFormElement;
    await act(async () => { fireEvent.submit(satisfyForm); fireEvent.submit(waiveForm); });
    expect(mocks.satisfy).toHaveBeenCalledOnce();
    expect(mocks.waive).not.toHaveBeenCalled();
    resolve({ ok: true, resolution: { status: "satisfied" } });
    await screen.findByText("Occurrence satisfied.");
  });

  it("keeps internal IDs out of rendered DOM and provides accessible names", () => {
    const { container } = render(<ServiceOccurrenceResolutionControls occurrenceId={occurrenceId} />);
    expect(screen.getByText("Satisfy occurrence")).toBeTruthy();
    expect(screen.getByText("Waive occurrence")).toBeTruthy();
    expect(container.innerHTML).not.toContain(occurrenceId);
    expect(container.innerHTML).not.toContain(operationOne);
  });
});
