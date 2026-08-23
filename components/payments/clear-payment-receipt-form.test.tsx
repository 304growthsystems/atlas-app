// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { hydrateRoot, type Root } from "react-dom/client";
import { renderToString } from "react-dom/server";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  clearReceipt: vi.fn(),
  refresh: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  clearPaymentReceipt: mocks.clearReceipt,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  ClearPaymentReceiptForm,
  performClearPaymentReceiptOperation,
} from "./clear-payment-receipt-form";

const props = {
  receiptId: "00000000-0000-4000-8000-000000000601",
  advertiserName: "Atlas Dental",
  formattedGrossAmount: "USD 100.00",
  receivedAtDisplay: "Jan 1, 2026, 10:00 AM",
};

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm(overrides: Partial<typeof props> = {}) {
  return render(<ClearPaymentReceiptForm {...props} {...overrides} />);
}

function setClearedAt(value: string) {
  fireEvent.change(document.querySelector('input[type="datetime-local"]') as HTMLInputElement, {
    target: { value },
  });
}

function setReference(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: /Clearance reference \(optional\)/i }), {
    target: { value },
  });
}

function submitButton() {
  return screen.getByRole("button", { name: /record receipt clearance/i }) as HTMLButtonElement;
}

beforeEach(() => {
  vi.clearAllMocks();
});

afterEach(() => {
  cleanup();
});

describe("ClearPaymentReceiptForm", () => {
  it("keeps controlled fields disabled until hydration owns their state", async () => {
    const container = document.createElement("div");
    container.innerHTML = renderToString(<ClearPaymentReceiptForm {...props} />);
    document.body.append(container);

    expect((container.querySelector('input[type="datetime-local"]') as HTMLInputElement).disabled)
      .toBe(true);
    expect((container.querySelector('input[type="text"]') as HTMLInputElement).disabled)
      .toBe(true);
    expect((container.querySelector('button[type="submit"]') as HTMLButtonElement).disabled)
      .toBe(true);

    const recoverableError = vi.fn();
    let root: Root | undefined;
    await act(async () => {
      root = hydrateRoot(container, <ClearPaymentReceiptForm {...props} />, {
        onRecoverableError: recoverableError,
      });
    });

    expect((container.querySelector('input[type="datetime-local"]') as HTMLInputElement).disabled)
      .toBe(false);
    expect((container.querySelector('input[type="text"]') as HTMLInputElement).disabled)
      .toBe(false);
    expect((container.querySelector('button[type="submit"]') as HTMLButtonElement).disabled)
      .toBe(false);
    expect(recoverableError).not.toHaveBeenCalled();

    await act(async () => root?.unmount());
    container.remove();
  });

  it("submits only the accepted clearance fields and never sends display-only amount text", async () => {
    mocks.clearReceipt.mockResolvedValue({
      ok: true,
      message: "Payment receipt cleared.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    setClearedAt("2026-01-01T10:30");
    setReference("  Bank settlement  ");

    fireEvent.click(submitButton());
    await screen.findByText("Payment receipt cleared.");

    expect(Object.keys(mocks.clearReceipt.mock.calls[0][0]).sort()).toEqual([
      "clearanceReference",
      "clearedAt",
      "receiptId",
    ]);
    expect(mocks.clearReceipt.mock.calls[0][0]).toMatchObject({
      receiptId: props.receiptId,
      clearanceReference: "Bank settlement",
    });
    expect(JSON.stringify(mocks.clearReceipt.mock.calls[0][0])).not.toContain("USD 100.00");
    expect(JSON.stringify(mocks.clearReceipt.mock.calls[0][0])).not.toContain("advertiser");
    expect(JSON.stringify(mocks.clearReceipt.mock.calls[0][0])).not.toContain("organization");
    expect(JSON.stringify(mocks.clearReceipt.mock.calls[0][0])).not.toContain("role");
  });

  it("rejects an invalid receipt id locally", async () => {
    renderForm({ receiptId: "not-a-uuid" });
    setClearedAt("2026-01-01T10:30");

    fireEvent.click(submitButton());
    await screen.findByText("Select a valid payment receipt.");
    expect(mocks.clearReceipt).not.toHaveBeenCalled();
  });

  it("rejects blank and invalid datetime values locally", async () => {
    renderForm();

    fireEvent.click(submitButton());
    await screen.findByText("Enter a valid date and time.");
    expect(mocks.clearReceipt).not.toHaveBeenCalled();

    setClearedAt("2026-02-30T10:30");
    fireEvent.click(submitButton());
    await screen.findByText("Enter a valid date and time.");
  });

  it("enforces the client-side unicode reference limit", async () => {
    renderForm();
    setClearedAt("2026-01-01T10:30");
    setReference(`${"a".repeat(159)}😀😀`);

    fireEvent.click(submitButton());
    await screen.findByText("Clearance reference must be 160 characters or fewer.");
    expect(mocks.clearReceipt).not.toHaveBeenCalled();
  });

  it("prevents synchronous duplicate submissions", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.clearReceipt.mockReturnValue(pending.promise);
    renderForm();
    setClearedAt("2026-01-01T10:30");

    await act(async () => {
      submitButton().click();
      submitButton().click();
    });

    expect(mocks.clearReceipt).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment receipt cleared.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Payment receipt cleared.");
  });

  it.each([
    ["first success", { ok: true, message: "Payment receipt cleared.", replayed: false, refreshRecommended: true }],
    ["replay success", { ok: true, message: "This payment receipt was already cleared.", replayed: true, refreshRecommended: true }],
  ] as const)("treats %s as terminal", async (_label, result) => {
    mocks.clearReceipt.mockResolvedValue(result);
    renderForm();
    setClearedAt("2026-01-01T10:30");

    fireEvent.click(submitButton());
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("unlocks after safe failures", async () => {
    mocks.clearReceipt.mockResolvedValue({
      ok: false,
      message: "The related financial record is no longer available.",
      refreshRecommended: true,
    });
    renderForm();
    setClearedAt("2026-01-01T10:30");

    fireEvent.click(submitButton());
    await screen.findByText("The related financial record is no longer available.");

    expect(submitButton().disabled).toBe(false);
    expect(mocks.refresh).not.toHaveBeenCalled();
  });

  it("unlocks after malformed results and never shows sensitive fields", async () => {
    const { container } = renderForm();
    setClearedAt("2026-01-01T10:30");
    setReference("Sensitive clearance reference");
    mocks.clearReceipt.mockResolvedValue({
      ok: false,
      message: "unsafe",
      refreshRecommended: false,
      evidenceId: "00000000-0000-4000-8000-000000000999",
    });

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");

    expect(screen.queryByText("unsafe")).toBeNull();
    expect(screen.queryByText("Sensitive clearance reference")).toBeNull();
    expect(container.textContent).not.toContain(props.receiptId);
  });

  it("preserves success when router refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.clearReceipt.mockResolvedValue({
      ok: true,
      message: "Payment receipt cleared.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    setClearedAt("2026-01-01T10:30");

    fireEvent.click(submitButton());
    await screen.findByText("Payment receipt cleared.");
    expect(submitButton().disabled).toBe(true);
  });

  it("guards direct helper reentry with one synchronous lock", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    const submit = vi.fn().mockReturnValue(pending.promise);
    const lock = { current: false };

    const first = performClearPaymentReceiptOperation({
      draft: {
        receiptId: props.receiptId,
        clearedAtLocal: "2026-01-01T10:30",
        clearanceReference: "",
      },
      lock,
      submit,
      refresh: mocks.refresh,
    });
    const second = await performClearPaymentReceiptOperation({
      draft: {
        receiptId: props.receiptId,
        clearedAtLocal: "2026-01-01T10:30",
        clearanceReference: "",
      },
      lock,
      submit,
      refresh: mocks.refresh,
    });

    expect(second).toEqual({ started: false });
    expect(submit).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment receipt cleared.",
      replayed: false,
      refreshRecommended: true,
    });
    await first;
  });
});
