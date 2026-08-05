// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  recordReversal: vi.fn(),
  refresh: vi.fn(),
  randomUuid: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  recordPaymentAllocationReversal: mocks.recordReversal,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  RecordPaymentAllocationReversalForm,
  performRecordPaymentAllocationReversalOperation,
  resolveReversalAttemptOperationId,
  validateRecordPaymentAllocationReversalSubmission,
} from "./record-payment-allocation-reversal-form";

const props = {
  paymentAllocationId: "00000000-0000-4000-8000-000000000701",
  advertiserName: "Atlas Dental",
  campaignName: "Spring Campaign",
  slotIdentifier: "A-01",
  formattedAllocatedAmount: "USD 100.00",
  formattedReversedAmount: "USD 20.00",
  formattedRemainingReversibleAmount: "USD 80.00",
};

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm(overrides: Partial<typeof props> = {}) {
  return render(<RecordPaymentAllocationReversalForm {...props} {...overrides} />);
}

function setType(value: string) {
  fireEvent.change(screen.getByRole("combobox", { name: /Reversal type/i }), {
    target: { value },
  });
}

function setAmount(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: /Reversal amount/i }), {
    target: { value },
  });
}

function setEffectiveAt(value: string) {
  fireEvent.change(document.querySelector('input[type="datetime-local"]') as HTMLInputElement, {
    target: { value },
  });
}

function setReason(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: /Reason/i }), {
    target: { value },
  });
}

function submitButton() {
  return screen.getByRole("button", { name: /record reversal/i }) as HTMLButtonElement;
}

function fillValidForm() {
  setType("refund");
  setAmount(" 005.00 ");
  setEffectiveAt("2026-01-01T10:00");
  setReason("  Evidence packet  ");
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUuid
    .mockReturnValueOnce("00000000-0000-4000-8000-00000000b001")
    .mockReturnValueOnce("00000000-0000-4000-8000-00000000b002")
    .mockReturnValue("00000000-0000-4000-8000-00000000b003");
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUuid);
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("RecordPaymentAllocationReversalForm local validation", () => {
  it("rejects invalid allocation id locally", async () => {
    renderForm({ paymentAllocationId: "not-a-uuid" });
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("Select a valid payment allocation.");
    expect(mocks.recordReversal).not.toHaveBeenCalled();
  });

  it("requires a supported reversal type", async () => {
    renderForm();
    setAmount("5.00");
    setEffectiveAt("2026-01-01T10:00");
    setReason("Evidence");

    fireEvent.click(submitButton());
    await screen.findByText("Select a supported reversal type.");

    setType("invalid");
    fireEvent.click(submitButton());
    await screen.findByText("Select a supported reversal type.");
    expect(mocks.recordReversal).not.toHaveBeenCalled();
  });

  it("requires nonblank amount", async () => {
    renderForm();
    setType("refund");
    setEffectiveAt("2026-01-01T10:00");
    setReason("Evidence");

    fireEvent.click(submitButton());
    await screen.findByText("Enter a reversal amount.");
    expect(mocks.recordReversal).not.toHaveBeenCalled();
  });

  it("requires valid datetime-local input and converts to explicit iso", () => {
    const blank = validateRecordPaymentAllocationReversalSubmission({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "5.00",
      effectiveAtLocal: "",
      reason: "Evidence",
    });
    expect(blank.ok).toBe(false);

    const invalid = validateRecordPaymentAllocationReversalSubmission({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "5.00",
      effectiveAtLocal: "2026-02-30T10:00",
      reason: "Evidence",
    });
    expect(invalid.ok).toBe(false);

    const valid = validateRecordPaymentAllocationReversalSubmission({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "5.00",
      effectiveAtLocal: "2026-01-01T10:00",
      reason: "Evidence",
    });
    expect(valid.ok).toBe(true);
    if (valid.ok) {
      expect(valid.value.canonicalPayload.effectiveAt).toMatch(/^2026-01-01T/);
      expect(valid.value.canonicalPayload.effectiveAt.endsWith("Z")).toBe(true);
    }
  });

  it("enforces required reason and unicode maximum", () => {
    const blankReason = validateRecordPaymentAllocationReversalSubmission({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "5.00",
      effectiveAtLocal: "2026-01-01T10:00",
      reason: "   ",
    });
    expect(blankReason.ok).toBe(false);

    const overLimit = `${"a".repeat(999)}😀😀`;
    const overLimitReason = validateRecordPaymentAllocationReversalSubmission({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "5.00",
      effectiveAtLocal: "2026-01-01T10:00",
      reason: overLimit,
    });
    expect(overLimitReason.ok).toBe(false);
  });

  it("supports refund, dispute, and chargeback values", async () => {
    renderForm();
    for (const value of ["refund", "dispute", "chargeback"] as const) {
      mocks.recordReversal.mockResolvedValueOnce({
        ok: false,
        message: "Retryable.",
        refreshRecommended: false,
      });
      setType(value);
      setAmount("5.00");
      setEffectiveAt("2026-01-01T10:00");
      setReason("Evidence");

      fireEvent.click(submitButton());
      await screen.findByText("Retryable.");
      expect(mocks.recordReversal.mock.calls.at(-1)?.[0].reversalType).toBe(value);
    }
  });
});

describe("RecordPaymentAllocationReversalForm submission behavior", () => {
  it("submits exact accepted action keys and omits forbidden fields", async () => {
    mocks.recordReversal.mockResolvedValue({
      ok: true,
      message: "Payment reversal recorded.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("Payment reversal recorded.");

    expect(Object.keys(mocks.recordReversal.mock.calls[0][0]).sort()).toEqual([
      "effectiveAt",
      "operationId",
      "paymentAllocationId",
      "reason",
      "reversalAmount",
      "reversalType",
    ]);
    expect(mocks.recordReversal.mock.calls[0][0]).toMatchObject({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "005.00",
      reason: "Evidence packet",
    });
    const payload = JSON.stringify(mocks.recordReversal.mock.calls[0][0]);
    for (const forbidden of [
      "receiptId",
      "placementId",
      "paymentRequirementId",
      "advertiserId",
      "campaignId",
      "organization",
      "role",
      "membership",
      "USD 100.00",
      "USD 80.00",
    ]) {
      expect(payload).not.toContain(forbidden);
    }
  });

  it("reuses operation id for exact and canonical-equivalent retries", async () => {
    const attemptRef = { current: null as { canonicalPayloadFingerprint: string; operationId: string } | null };
    const lock = { current: false };
    const submit = vi
      .fn()
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false });

    await performRecordPaymentAllocationReversalOperation({
      draft: {
        paymentAllocationId: props.paymentAllocationId,
        reversalType: "refund",
        reversalAmount: "10.00",
        effectiveAtLocal: "2026-01-01T10:00",
        reason: "Evidence",
      },
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000b001",
      refresh: mocks.refresh,
    });

    await performRecordPaymentAllocationReversalOperation({
      draft: {
        paymentAllocationId: props.paymentAllocationId,
        reversalType: "refund",
        reversalAmount: "10.00",
        effectiveAtLocal: "2026-01-01T10:00",
        reason: "Evidence",
      },
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000b002",
      refresh: mocks.refresh,
    });

    await performRecordPaymentAllocationReversalOperation({
      draft: {
        paymentAllocationId: props.paymentAllocationId,
        reversalType: " refund ",
        reversalAmount: " 10.00 ",
        effectiveAtLocal: "2026-01-01T10:00",
        reason: " Evidence ",
      },
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000b003",
      refresh: mocks.refresh,
    });

    expect(submit).toHaveBeenCalledTimes(3);
    expect(submit.mock.calls[0][0].operationId).toBe("00000000-0000-4000-8000-00000000b001");
    expect(submit.mock.calls[1][0].operationId).toBe("00000000-0000-4000-8000-00000000b001");
    expect(submit.mock.calls[2][0].operationId).toBe("00000000-0000-4000-8000-00000000b001");
  });

  it("generates new operation ids when type, amount, timestamp, or reason changes", () => {
    const first = resolveReversalAttemptOperationId({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "refund",
      reversalAmount: "10.00",
      effectiveAt: "2026-01-01T10:00:00.000Z",
      reason: "Evidence",
    }, null, () => "00000000-0000-4000-8000-00000000b001");

    const changedType = resolveReversalAttemptOperationId({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "dispute",
      reversalAmount: "10.00",
      effectiveAt: "2026-01-01T10:00:00.000Z",
      reason: "Evidence",
    }, {
      canonicalPayloadFingerprint: first.fingerprint,
      operationId: first.operationId,
    }, () => "00000000-0000-4000-8000-00000000b002");

    const changedAmount = resolveReversalAttemptOperationId({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "dispute",
      reversalAmount: "10.01",
      effectiveAt: "2026-01-01T10:00:00.000Z",
      reason: "Evidence",
    }, {
      canonicalPayloadFingerprint: changedType.fingerprint,
      operationId: changedType.operationId,
    }, () => "00000000-0000-4000-8000-00000000b003");

    const changedTime = resolveReversalAttemptOperationId({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "dispute",
      reversalAmount: "10.01",
      effectiveAt: "2026-01-01T10:01:00.000Z",
      reason: "Evidence",
    }, {
      canonicalPayloadFingerprint: changedAmount.fingerprint,
      operationId: changedAmount.operationId,
    }, () => "00000000-0000-4000-8000-00000000b004");

    const changedReason = resolveReversalAttemptOperationId({
      paymentAllocationId: props.paymentAllocationId,
      reversalType: "dispute",
      reversalAmount: "10.01",
      effectiveAt: "2026-01-01T10:01:00.000Z",
      reason: "Different evidence",
    }, {
      canonicalPayloadFingerprint: changedTime.fingerprint,
      operationId: changedTime.operationId,
    }, () => "00000000-0000-4000-8000-00000000b005");

    expect(changedType.operationId).toBe("00000000-0000-4000-8000-00000000b002");
    expect(changedAmount.operationId).toBe("00000000-0000-4000-8000-00000000b003");
    expect(changedTime.operationId).toBe("00000000-0000-4000-8000-00000000b004");
    expect(changedReason.operationId).toBe("00000000-0000-4000-8000-00000000b005");
  });

  it("prevents synchronous duplicate submissions", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.recordReversal.mockReturnValue(pending.promise);
    renderForm();
    fillValidForm();

    await act(async () => {
      submitButton().click();
      submitButton().click();
    });

    expect(mocks.recordReversal).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment reversal recorded.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Payment reversal recorded.");
  });

  it("permits retry after safe failure, malformed result, and thrown action failure", async () => {
    mocks.recordReversal
      .mockResolvedValueOnce({ ok: false, message: "Review the financial transaction details.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "unsafe", refreshRecommended: false, constraint: "secret" })
      .mockRejectedValueOnce(new Error("boom"))
      .mockResolvedValueOnce({ ok: true, message: "This payment reversal was already recorded.", replayed: true, refreshRecommended: true });

    const { container } = renderForm();
    fillValidForm();
    setReason("Highly sensitive reversal reason");

    fireEvent.click(submitButton());
    await screen.findByText("Review the financial transaction details.");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");
    expect(screen.queryByText("unsafe")).toBeNull();
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("The payment reversal could not be recorded.");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("This payment reversal was already recorded.");
    expect(screen.getByRole("status").textContent).not.toContain("Highly sensitive reversal reason");
    expect(container.innerHTML).not.toContain(props.paymentAllocationId);
    expect(container.innerHTML).not.toContain("00000000-0000-4000-8000-00000000b001");
  });

  it.each([
    ["first success", { ok: true, message: "Payment reversal recorded.", replayed: false, refreshRecommended: true }],
    ["replay success", { ok: true, message: "This payment reversal was already recorded.", replayed: true, refreshRecommended: true }],
  ] as const)("treats %s as terminal and refreshes only after success", async (_label, result) => {
    mocks.recordReversal.mockResolvedValue(result);
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(submitButton());
    expect(mocks.recordReversal).toHaveBeenCalledTimes(1);
  });

  it("preserves success when refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.recordReversal.mockResolvedValue({
      ok: true,
      message: "Payment reversal recorded.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    fillValidForm();

    fireEvent.click(submitButton());
    await screen.findByText("Payment reversal recorded.");
    expect(submitButton().disabled).toBe(true);
  });
});
