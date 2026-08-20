// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  useActionState: vi.fn(),
  formAction: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("@/app/actions", () => ({ reserveSlot: vi.fn() }));

import { ReserveForm, type ReservationOpportunityOption } from "./reserve-form";

const advertiserKey = `cc1_${"c".repeat(64)}`;
const campaignId = "10000000-0000-4000-8000-000000000003";
const secondAdvertiserId = "10000000-0000-4000-8000-000000000002";
const operationId = "20000000-0000-4000-8000-000000000001";
const renewalKey = `cc1_${"a".repeat(64)}`;
const secondKey = `cc1_${"b".repeat(64)}`;
const renewal: ReservationOpportunityOption = {
  opportunityKey: renewalKey,
  advertiserRef: advertiserKey,
  advertiserName: "Atlas Dental",
  stage: "renewal_due",
  assignedOwnerName: "Morgan Lee",
  sourceCampaignName: "Summer Guide",
  isRenewal: true,
};
const followUp: ReservationOpportunityOption = {
  opportunityKey: secondKey,
  advertiserRef: advertiserKey,
  advertiserName: "Atlas Dental",
  stage: "follow_up",
  assignedOwnerName: "Taylor Reed",
  sourceCampaignName: null,
  isRenewal: false,
};

function renderForm(
  opportunities: ReservationOpportunityOption[],
  focusedOpportunityKey: string | null = null,
) {
  return render(
    <ReserveForm
      campaignId={campaignId}
      slotId="30000000-0000-4000-8000-000000000001"
      price={12500}
      advertisers={[
        { id: advertiserKey, name: "Atlas Dental" },
        { id: secondAdvertiserId, name: "Atlas Bakery" },
      ]}
      opportunities={opportunities}
      focusedOpportunityKey={focusedOpportunityKey}
    />,
  );
}

beforeEach(() => {
  mocks.useActionState.mockReset();
  mocks.formAction.mockReset();
  mocks.randomUUID.mockReset().mockReturnValue(operationId);
  mocks.useActionState.mockReturnValue([{}, mocks.formAction, false]);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("reservation Opportunity selection", () => {
  it("preselects the one eligible Opportunity from focused renewal context", () => {
    const { container } = renderForm([renewal], renewalKey);

    expect((screen.getByLabelText("Advertiser") as HTMLSelectElement).value)
      .toBe(advertiserKey);
    expect(container.querySelector('input[name="opportunityKey"]'))
      .toHaveProperty("value", renewalKey);
    expect(screen.queryByLabelText("Opportunity")).toBeNull();
    expect(screen.getByText(/renewal after Summer Guide - Morgan Lee/)).toBeTruthy();
  });

  it("requires explicit selection when several Opportunities are eligible", () => {
    renderForm([renewal, followUp]);
    fireEvent.change(screen.getByLabelText("Advertiser"), {
      target: { value: advertiserKey },
    });
    const selector = screen.getByRole("combobox", { name: /^Opportunity/ }) as HTMLSelectElement;

    expect(selector.required).toBe(true);
    expect(selector.value).toBe("");
    expect(screen.getByText("Other active Opportunities will remain unchanged."))
      .toBeTruthy();

    fireEvent.change(selector, { target: { value: secondKey } });
    expect(selector.value).toBe(secondKey);
  });

  it("requires a fresh explicit choice when focused context has several eligible Opportunities", () => {
    renderForm([renewal, followUp], renewalKey);

    expect((screen.getByRole("combobox", { name: /^Opportunity/ }) as HTMLSelectElement).value)
      .toBe("");
  });

  it("keeps the general reservation path when no Opportunity is eligible", () => {
    const { container } = renderForm([]);
    fireEvent.change(screen.getByLabelText("Advertiser"), {
      target: { value: secondAdvertiserId },
    });

    expect(screen.getByText(/No active Opportunity is eligible/)).toBeTruthy();
    expect(container.querySelector('input[name="opportunityKey"]')).toBeNull();
  });

  it("creates one operation identity and blocks same-tick duplicate submission", () => {
    const { container } = renderForm([renewal], renewalKey);
    const form = screen.getByRole("button", { name: "Confirm reservation" })
      .closest("form") as HTMLFormElement;

    fireEvent.submit(form);
    fireEvent.submit(form);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect((container.querySelector('input[name="operationId"]') as HTMLInputElement).value)
      .toBe(operationId);
  });

  it("reuses the operation identity for an unchanged failed retry", () => {
    const view = renderForm([renewal], renewalKey);
    let form = screen.getByRole("button", { name: "Confirm reservation" })
      .closest("form") as HTMLFormElement;
    fireEvent.submit(form);

    mocks.useActionState.mockReturnValue([{
      message: "The selected Opportunity changed. Refresh and try again.",
    }, mocks.formAction, false]);
    view.rerender(
      <ReserveForm
        campaignId={campaignId}
        slotId="30000000-0000-4000-8000-000000000001"
        price={12500}
        advertisers={[
          { id: advertiserKey, name: "Atlas Dental" },
          { id: secondAdvertiserId, name: "Atlas Bakery" },
        ]}
        opportunities={[renewal]}
        focusedOpportunityKey={renewalKey}
      />,
    );
    form = screen.getByRole("button", { name: "Confirm reservation" })
      .closest("form") as HTMLFormElement;
    fireEvent.submit(form);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect((form.elements.namedItem("operationId") as HTMLInputElement).value)
      .toBe(operationId);
  });

  it.each([
    [{}, true, "Saving..."],
    [{ success: true, message: "Slot reserved." }, false, "Confirm reservation"],
  ])("locks pending and terminal states", (state, pending, label) => {
    mocks.useActionState.mockReturnValue([state, mocks.formAction, pending]);
    renderForm([renewal], renewalKey);

    const button = screen.getByRole("button", { name: label }) as HTMLButtonElement;
    expect(button.disabled).toBe(true);
  });
});
