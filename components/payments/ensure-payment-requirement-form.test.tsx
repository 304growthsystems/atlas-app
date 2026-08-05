// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  ensureRequirement: vi.fn(),
  refresh: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  ensurePlacementPaymentRequirement: mocks.ensureRequirement,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  EnsurePaymentRequirementForm,
  performEnsurePaymentRequirementOperation,
  type EnsurePaymentRequirementFormProps,
} from "./ensure-payment-requirement-form";

const props: EnsurePaymentRequirementFormProps = {
  placementId: "00000000-0000-4000-8000-000000000101",
  advertiserName: "Atlas Dental",
  campaignName: "Spring Campaign",
  slotIdentifier: "A-01",
  formattedSalePrice: "USD 100.00",
};

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm(overrides: Partial<EnsurePaymentRequirementFormProps> = {}) {
  return render(<EnsurePaymentRequirementForm {...props} {...overrides} />);
}

function submitButton() {
  return screen.getByRole("button", {
    name: /create payment requirement/i,
  }) as HTMLButtonElement;
}

beforeEach(() => {
  vi.clearAllMocks();
});

afterEach(() => {
  cleanup();
});

describe("EnsurePaymentRequirementForm", () => {
  it("renders informational sale price copy without visible raw placement identifiers", () => {
    renderForm();

    expect(screen.getByText(/authoritative full Placement sale price of USD 100.00/i)).toBeTruthy();
    expect(screen.getByText(/Atlas Dental in Spring Campaign, Slot A-01/i)).toBeTruthy();
    expect(screen.queryByText(props.placementId)).toBeNull();
  });

  it("submits only the placementId action payload", async () => {
    mocks.ensureRequirement.mockResolvedValue({
      ok: true,
      message: "Payment requirement established.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();

    fireEvent.click(submitButton());
    await screen.findByText("Payment requirement established.");

    expect(mocks.ensureRequirement).toHaveBeenCalledWith({ placementId: props.placementId });
    expect(Object.keys(mocks.ensureRequirement.mock.calls[0][0])).toEqual(["placementId"]);
    expect(JSON.stringify(mocks.ensureRequirement.mock.calls[0][0])).not.toContain("USD 100.00");
    expect(JSON.stringify(mocks.ensureRequirement.mock.calls[0][0])).not.toContain("organization");
    expect(JSON.stringify(mocks.ensureRequirement.mock.calls[0][0])).not.toContain("campaign");
    expect(JSON.stringify(mocks.ensureRequirement.mock.calls[0][0])).not.toContain("advertiser");
  });

  it("prevents same-tick duplicate submissions with a synchronous lock", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.ensureRequirement.mockReturnValue(pending.promise);
    renderForm();

    await act(async () => {
      submitButton().click();
      submitButton().click();
    });

    expect(mocks.ensureRequirement).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment requirement established.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Payment requirement established.");
  });

  it("rejects an invalid placement id locally", async () => {
    renderForm({ placementId: "not-a-uuid" });

    fireEvent.click(submitButton());
    await screen.findByText("Select a valid placement.");

    expect(mocks.ensureRequirement).not.toHaveBeenCalled();
    expect(submitButton().disabled).toBe(false);
  });

  it.each([
    ["first success", false, "Payment requirement established."],
    ["replay success", true, "The payment requirement was already established."],
  ])("keeps %s terminal and refreshes once", async (_label, replayed, message) => {
    mocks.ensureRequirement.mockResolvedValue({
      ok: true,
      message,
      replayed,
      refreshRecommended: true,
    });
    renderForm();

    fireEvent.click(submitButton());
    await screen.findByText(message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(submitButton());
    expect(mocks.ensureRequirement).toHaveBeenCalledTimes(1);
  });

  it("unlocks after a safe failure result", async () => {
    mocks.ensureRequirement.mockResolvedValue({
      ok: false,
      message: "The related financial record is no longer available.",
      refreshRecommended: true,
    });
    renderForm();

    fireEvent.click(submitButton());
    await screen.findByText("The related financial record is no longer available.");

    expect(submitButton().disabled).toBe(false);
    expect(mocks.refresh).not.toHaveBeenCalled();
    fireEvent.click(submitButton());
    expect(mocks.ensureRequirement).toHaveBeenCalledTimes(2);
  });

  it("unlocks after a malformed action result with a generic message", async () => {
    mocks.ensureRequirement.mockResolvedValue({
      ok: false,
      message: "secret",
      refreshRecommended: false,
      sqlstate: "23505",
    });
    renderForm();

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");

    expect(screen.queryByText("secret")).toBeNull();
    expect(submitButton().disabled).toBe(false);
  });

  it("preserves success even if router refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.ensureRequirement.mockResolvedValue({
      ok: true,
      message: "Payment requirement established.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();

    fireEvent.click(submitButton());
    await screen.findByText("Payment requirement established.");

    expect(submitButton().disabled).toBe(true);
    expect(mocks.ensureRequirement).toHaveBeenCalledTimes(1);
  });

  it("guards direct helper reentry synchronously", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    const lock = { current: false };
    const submit = vi.fn().mockReturnValue(pending.promise);

    const first = performEnsurePaymentRequirementOperation({
      placementId: props.placementId,
      lock,
      submit,
      refresh: mocks.refresh,
    });
    const second = await performEnsurePaymentRequirementOperation({
      placementId: props.placementId,
      lock,
      submit,
      refresh: mocks.refresh,
    });

    expect(second).toEqual({ started: false });
    expect(submit).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment requirement established.",
      replayed: false,
      refreshRecommended: true,
    });
    await first;
  });
});
