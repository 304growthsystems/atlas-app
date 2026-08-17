// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  confirm: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({ confirmReservedPlacement: mocks.confirm }));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { ConfirmSaleForm } from "./confirm-sale-form";

const placementId = "80000000-0000-4000-8000-000000000001";
const operationId = "90000000-0000-4000-8000-000000000001";

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUUID.mockReturnValue(operationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("ConfirmSaleForm", () => {
  it("shows plain-language sale ownership and artwork guidance", () => {
    const { container } = render(
      <ConfirmSaleForm placementId={placementId} advertiserName="Atlas Dental" slotIdentifier="A-01" />,
    );

    expect(screen.getByRole("button", { name: "Confirm Sale" })).toBeTruthy();
    expect(screen.getByText("Payment is satisfied. Confirm that Atlas Dental owns A-01.")).toBeTruthy();
    expect(container.textContent).not.toContain(placementId);
    expect(container.querySelector('input[type="hidden"]')).toBeNull();
  });

  it("submits only a placement and stable operation identity, then refreshes on success", async () => {
    mocks.confirm.mockResolvedValue({
      ok: true,
      message: "Sale confirmed.",
      replayed: false,
      refreshRecommended: true,
    });
    render(
      <ConfirmSaleForm placementId={placementId} advertiserName="Atlas Dental" slotIdentifier="A-01" />,
    );

    fireEvent.submit(screen.getByRole("button", { name: "Confirm Sale" }).closest("form")!);

    expect(await screen.findByText("Sale confirmed.")).toBeTruthy();
    expect(screen.getByText("Atlas Dental owns A-01.")).toBeTruthy();
    expect(screen.getByRole("link", { name: "obtain or complete artwork" }).getAttribute("href")).toBe("/artwork");
    expect(mocks.confirm).toHaveBeenCalledWith({ placementId, operationId });
    expect(Object.keys(mocks.confirm.mock.calls[0][0]).sort()).toEqual(["operationId", "placementId"]);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("reuses the operation identity after a safe failure", async () => {
    mocks.confirm
      .mockResolvedValueOnce({ ok: false, message: "Refresh and try again.", refreshRecommended: true })
      .mockResolvedValueOnce({ ok: true, message: "Sale confirmed.", replayed: true, refreshRecommended: true });
    render(
      <ConfirmSaleForm placementId={placementId} advertiserName="Atlas Dental" slotIdentifier="A-01" />,
    );

    const form = screen.getByRole("button", { name: "Confirm Sale" }).closest("form")!;
    fireEvent.submit(form);
    await screen.findByText("Refresh and try again.");
    fireEvent.submit(form);
    await screen.findByText("Sale confirmed.");

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect(mocks.confirm.mock.calls[0][0].operationId).toBe(operationId);
    expect(mocks.confirm.mock.calls[1][0].operationId).toBe(operationId);
  });

  it("rejects a malformed placement locally", async () => {
    render(
      <ConfirmSaleForm placementId="bad" advertiserName="Atlas Dental" slotIdentifier="A-01" />,
    );
    fireEvent.submit(screen.getByRole("button", { name: "Confirm Sale" }).closest("form")!);

    expect((await screen.findByRole("alert")).textContent).toContain("reservation reference is invalid");
    expect(mocks.confirm).not.toHaveBeenCalled();
  });
});
