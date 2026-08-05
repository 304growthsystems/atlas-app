// @vitest-environment jsdom

import {
  act,
  cleanup,
  fireEvent,
  render,
  screen,
  within,
} from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  recordReceipt: vi.fn(),
  refresh: vi.fn(),
  randomUuid: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  recordPaymentReceipt: mocks.recordReceipt,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  RecordPaymentReceiptForm,
  localDateTimeValueToIso,
  performRecordPaymentReceiptOperation,
  resolveReceiptAttemptOperationId,
  validateRecordPaymentReceiptSubmission,
} from "./record-payment-receipt-form";

const advertiserOptions = [
  {
    advertiserId: "00000000-0000-4000-8000-000000000201",
    advertiserName: "Atlas Dental",
  },
  {
    advertiserId: "00000000-0000-4000-8000-000000000202",
    advertiserName: "North Clinic",
  },
];

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm(options = advertiserOptions) {
  return render(<RecordPaymentReceiptForm advertiserOptions={options} />);
}

function selectAdvertiser(value: string) {
  fireEvent.change(screen.getByRole("combobox", { name: "Advertiser" }), {
    target: { value },
  });
}

function setAmount(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: "Gross amount" }), {
    target: { value },
  });
}

function setCurrency(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: "Currency" }), {
    target: { value },
  });
}

function setReceivedAt(value: string) {
  fireEvent.change(document.querySelector('input[type="datetime-local"]') as HTMLInputElement, {
    target: { value },
  });
}

function setPaymentMethod(value: string) {
  fireEvent.change(screen.getByRole("combobox", { name: "Payment method" }), {
    target: { value },
  });
}

function setReference(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: /Reference \(optional\)/i }), {
    target: { value },
  });
}

function submitButton() {
  return screen.getByRole("button", { name: /record payment receipt/i }) as HTMLButtonElement;
}

function fillValidForm() {
  selectAdvertiser(advertiserOptions[0].advertiserId);
  setAmount(" 001.20 ");
  setCurrency(" usd ");
  setReceivedAt("2026-01-01T10:00");
  setPaymentMethod("ach");
  setReference("  Ref-01  ");
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUuid
    .mockReturnValueOnce("00000000-0000-4000-8000-00000000a001")
    .mockReturnValueOnce("00000000-0000-4000-8000-00000000a002")
    .mockReturnValue("00000000-0000-4000-8000-00000000a003");
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUuid);
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("RecordPaymentReceiptForm rendering", () => {
  it("renders advertiser names without visible uuid labels and omits operation ids from the DOM", () => {
    const { container } = renderForm();

    const advertiserSelect = screen.getByRole("combobox", { name: "Advertiser" });
    expect(within(advertiserSelect).getByRole("option", { name: "Atlas Dental" })).toBeTruthy();
    expect(within(advertiserSelect).getByRole("option", { name: "North Clinic" })).toBeTruthy();
    expect(screen.queryByText(advertiserOptions[0].advertiserId)).toBeNull();
    expect(container.innerHTML).not.toContain("00000000-0000-4000-8000-00000000a001");
  });

  it("omits the form when no advertiser options are available", () => {
    renderForm([]);

    expect(screen.getByText("No active advertisers are available for receipt recording.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: /record payment receipt/i })).toBeNull();
  });
});

describe("RecordPaymentReceiptForm local validation and normalization", () => {
  it("rejects a blank advertiser locally", async () => {
    renderForm();
    setAmount("10.00");
    setCurrency("USD");
    setReceivedAt("2026-01-01T10:00");
    setPaymentMethod("cash");

    fireEvent.click(submitButton());
    await screen.findByText("Select an advertiser.");
    expect(mocks.recordReceipt).not.toHaveBeenCalled();
  });

  it("rejects a blank amount locally", async () => {
    renderForm();
    selectAdvertiser(advertiserOptions[0].advertiserId);
    setCurrency("USD");
    setReceivedAt("2026-01-01T10:00");
    setPaymentMethod("cash");

    fireEvent.click(submitButton());
    await screen.findByText("Enter a gross amount.");
    expect(mocks.recordReceipt).not.toHaveBeenCalled();
  });

  it("rejects an invalid currency locally", async () => {
    renderForm();
    selectAdvertiser(advertiserOptions[0].advertiserId);
    setAmount("10.00");
    setCurrency("US");
    setReceivedAt("2026-01-01T10:00");
    setPaymentMethod("cash");

    fireEvent.click(submitButton());
    await screen.findByText("Enter a three-letter currency code.");
    expect(mocks.recordReceipt).not.toHaveBeenCalled();
  });

  it("rejects blank and invalid datetime values locally", async () => {
    renderForm();
    selectAdvertiser(advertiserOptions[0].advertiserId);
    setAmount("10.00");
    setCurrency("USD");
    setPaymentMethod("cash");

    fireEvent.click(submitButton());
    await screen.findByText("Enter a valid date and time.");
    expect(mocks.recordReceipt).not.toHaveBeenCalled();

    setReceivedAt("2026-02-30T10:00");
    fireEvent.click(submitButton());
    await screen.findByText("Enter a valid date and time.");
    expect(mocks.recordReceipt).not.toHaveBeenCalled();
  });

  it("enforces the client-side reference unicode limit", () => {
    const overLimit = `${"a".repeat(159)}😀😀`;
    const result = validateRecordPaymentReceiptSubmission({
      advertiserId: advertiserOptions[0].advertiserId,
      grossAmount: "10.00",
      currency: "USD",
      receivedAtLocal: "2026-01-01T10:00",
      paymentMethod: "cash",
      reference: overLimit,
    });

    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.result.fieldErrors.reference).toEqual([
        "Reference must be 160 characters or fewer.",
      ]);
    }
  });

  it("converts a local datetime value to an explicit iso timestamp", () => {
    expect(localDateTimeValueToIso("2026-01-01T10:00")).toMatch(/^2026-01-01T/);
    expect(localDateTimeValueToIso("2026-02-30T10:00")).toBeNull();
  });

  it("normalizes fingerprint fields while preserving the raw amount for action submission", () => {
    const result = validateRecordPaymentReceiptSubmission({
      advertiserId: ` ${advertiserOptions[0].advertiserId} `,
      grossAmount: " 001.20 ",
      currency: " usd ",
      receivedAtLocal: "2026-01-01T10:00",
      paymentMethod: " ACH ",
      reference: "  Ref-01  ",
    });

    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.value.canonicalPayload).toMatchObject({
        advertiserId: advertiserOptions[0].advertiserId,
        grossAmount: "001.20",
        currency: "USD",
        paymentMethod: "ach",
        reference: "Ref-01",
      });
      expect(result.value.actionPayload.grossAmount).toBe(" 001.20 ");
    }
  });

  it("includes all six payment methods", () => {
    renderForm();

    const paymentMethodSelect = screen.getByRole("combobox", { name: "Payment method" });
    for (const label of ["Cash", "Check", "ACH", "Card", "Money order", "Other"]) {
      expect(within(paymentMethodSelect).getByRole("option", { name: label })).toBeTruthy();
    }
  });
});

describe("RecordPaymentReceiptForm submission behavior", () => {
  it("submits the exact accepted action input keys", async () => {
    mocks.recordReceipt.mockResolvedValue({
      ok: true,
      message: "Payment receipt recorded.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("Payment receipt recorded.");

    expect(Object.keys(mocks.recordReceipt.mock.calls[0][0]).sort()).toEqual([
      "advertiserId",
      "currency",
      "grossAmount",
      "operationId",
      "paymentMethod",
      "receivedAt",
      "reference",
    ]);
    expect(mocks.recordReceipt.mock.calls[0][0]).toMatchObject({
      advertiserId: advertiserOptions[0].advertiserId,
      grossAmount: " 001.20 ",
      currency: "USD",
      paymentMethod: "ach",
      reference: "Ref-01",
    });
    expect(JSON.stringify(mocks.recordReceipt.mock.calls[0][0])).not.toContain("organization");
    expect(JSON.stringify(mocks.recordReceipt.mock.calls[0][0])).not.toContain("role");
    expect(JSON.stringify(mocks.recordReceipt.mock.calls[0][0])).not.toContain("actor");
    expect(JSON.stringify(mocks.recordReceipt.mock.calls[0][0])).not.toContain("membership");
    expect(JSON.stringify(mocks.recordReceipt.mock.calls[0][0])).not.toContain("cents");
    expect(JSON.stringify(mocks.recordReceipt.mock.calls[0][0])).not.toContain("balance");
  });

  it("generates an operation id for the first canonical payload and reuses it for exact and canonical-equivalent retries", async () => {
    const attemptRef = { current: null as { canonicalPayloadFingerprint: string; operationId: string } | null };
    const lock = { current: false };
    const draft = {
      advertiserId: advertiserOptions[0].advertiserId,
      grossAmount: "10.00",
      currency: "usd",
      receivedAtLocal: "2026-01-01T10:00",
      paymentMethod: "ach",
      reference: " Ref ",
    };
    const submit = vi
      .fn()
      .mockResolvedValueOnce({ ok: false, message: "Retryable failure.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "Retryable failure.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "Retryable failure.", refreshRecommended: false });

    await performRecordPaymentReceiptOperation({
      draft,
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000a001",
      refresh: mocks.refresh,
    });
    await performRecordPaymentReceiptOperation({
      draft,
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000a002",
      refresh: mocks.refresh,
    });
    await performRecordPaymentReceiptOperation({
      draft: {
        ...draft,
        grossAmount: " 10.00 ",
        currency: " USD ",
        reference: "Ref",
      },
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000a003",
      refresh: mocks.refresh,
    });

    expect(submit).toHaveBeenCalledTimes(3);
    expect(submit.mock.calls[0][0].operationId).toBe("00000000-0000-4000-8000-00000000a001");
    expect(submit.mock.calls[1][0].operationId).toBe("00000000-0000-4000-8000-00000000a001");
    expect(submit.mock.calls[2][0].operationId).toBe("00000000-0000-4000-8000-00000000a001");
  });

  it("generates a new operation id when the canonical payload changes materially", async () => {
    const first = resolveReceiptAttemptOperationId({
      advertiserId: advertiserOptions[0].advertiserId,
      grossAmount: "10.00",
      currency: "USD",
      receivedAt: "2026-01-01T10:00:00.000Z",
      paymentMethod: "ach",
      reference: "Ref",
    }, null, () => "00000000-0000-4000-8000-00000000a001");

    const second = resolveReceiptAttemptOperationId({
      advertiserId: advertiserOptions[0].advertiserId,
      grossAmount: "10.01",
      currency: "USD",
      receivedAt: "2026-01-01T10:00:00.000Z",
      paymentMethod: "ach",
      reference: "Ref",
    }, {
      canonicalPayloadFingerprint: first.fingerprint,
      operationId: first.operationId,
    }, () => "00000000-0000-4000-8000-00000000a002");

    expect(second.operationId).toBe("00000000-0000-4000-8000-00000000a002");
  });

  it("prevents same-tick duplicate submit races", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.recordReceipt.mockReturnValue(pending.promise);
    renderForm();
    fillValidForm();

    await act(async () => {
      submitButton().click();
      fireEvent.submit(submitButton().form as HTMLFormElement);
    });

    expect(mocks.recordReceipt).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment receipt recorded.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Payment receipt recorded.");
  });

  it.each([
    ["first success", { ok: true, message: "Payment receipt recorded.", replayed: false, refreshRecommended: true }],
    ["replay success", { ok: true, message: "This payment receipt was already recorded.", replayed: true, refreshRecommended: true }],
  ] as const)("treats %s as terminal and refreshes only after success", async (_label, result) => {
    mocks.recordReceipt.mockResolvedValue(result);
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(submitButton());
    expect(mocks.recordReceipt).toHaveBeenCalledTimes(1);
  });

  it("permits exact retry after a safe failure", async () => {
    mocks.recordReceipt
      .mockResolvedValueOnce({ ok: false, message: "Review the financial transaction details.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: true, message: "This payment receipt was already recorded.", replayed: true, refreshRecommended: true });
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("Review the financial transaction details.");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("This payment receipt was already recorded.");
    expect(mocks.recordReceipt.mock.calls[0][0].operationId).toBe(mocks.recordReceipt.mock.calls[1][0].operationId);
  });

  it("permits safe retry after a malformed action result and never shows raw fields", async () => {
    mocks.recordReceipt
      .mockResolvedValueOnce({ ok: false, message: "Unsafe", refreshRecommended: false, sqlstate: "23505", operationId: "do-not-show" })
      .mockResolvedValueOnce({ ok: true, message: "Payment receipt recorded.", replayed: false, refreshRecommended: true });
    const { container } = renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");
    expect(screen.queryByText("Unsafe")).toBeNull();
    expect(container.innerHTML).not.toContain("do-not-show");

    fireEvent.click(submitButton());
    await screen.findByText("Payment receipt recorded.");
  });

  it("keeps success when router refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.recordReceipt.mockResolvedValue({
      ok: true,
      message: "Payment receipt recorded.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("Payment receipt recorded.");
    expect(submitButton().disabled).toBe(true);
  });

  it("does not show the submitted reference in the result output", async () => {
    mocks.recordReceipt.mockResolvedValue({
      ok: false,
      message: "Review the financial transaction details.",
      refreshRecommended: false,
    });
    renderForm();
    fillValidForm();
    setReference("Secret reference");

    fireEvent.click(submitButton());
    await screen.findByText("Review the financial transaction details.");
    expect(screen.queryByText("Secret reference")).toBeNull();
  });
});
