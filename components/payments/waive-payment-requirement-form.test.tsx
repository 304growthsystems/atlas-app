// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  waive: vi.fn(),
  refresh: vi.fn(),
  randomUuid: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  waivePlacementPaymentRequirement: mocks.waive,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  performWaiverOperation,
  resolveWaiverAttemptOperationId,
  validateWaiverSubmission,
  WaivePaymentRequirementForm,
} from "./waive-payment-requirement-form";

const props = {
  placementId: "00000000-0000-4000-8000-000000000101",
  advertiserName: "Atlas Dental",
  campaignName: "Spring Campaign",
  slotIdentifier: "A-01",
  formattedRequiredAmount: "USD 100.00",
  formattedNetClearedAmount: "USD 25.00",
};

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm(overrides: Partial<typeof props> = {}) {
  return render(<WaivePaymentRequirementForm {...props} {...overrides} />);
}

function reasonInput() {
  return screen.getByRole("textbox", { name: /Waiver reason/i }) as HTMLTextAreaElement;
}

function setReason(value: string) {
  fireEvent.change(reasonInput(), { target: { value } });
}

function submitButton() {
  return screen.getByRole("button", { name: /Waive full requirement/i }) as HTMLButtonElement;
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.randomUuid
    .mockReturnValueOnce("00000000-0000-4000-8000-00000000c001")
    .mockReturnValueOnce("00000000-0000-4000-8000-00000000c002")
    .mockReturnValue("00000000-0000-4000-8000-00000000c003");
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUuid);
});

afterEach(() => {
  vi.restoreAllMocks();
  cleanup();
});

describe("WaivePaymentRequirementForm local validation", () => {
  it("rejects an invalid placement id without generating an operation id", async () => {
    renderForm({ placementId: "not-a-uuid" });
    setReason("Approved exception");

    fireEvent.click(submitButton());
    await screen.findByText("Select a valid placement.");

    expect(mocks.waive).not.toHaveBeenCalled();
    expect(mocks.randomUuid).not.toHaveBeenCalled();
  });

  it("requires a nonblank reason", async () => {
    renderForm();
    setReason("   \n  ");

    fireEvent.click(submitButton());
    await screen.findByText("Enter a reason.");

    expect(mocks.waive).not.toHaveBeenCalled();
  });

  it("counts Unicode code points and enforces the exact 1,000-code-point maximum", () => {
    const atLimit = validateWaiverSubmission({
      placementId: props.placementId,
      reason: `${"a".repeat(999)}😀`,
    });
    const overLimit = validateWaiverSubmission({
      placementId: props.placementId,
      reason: `${"a".repeat(999)}😀😀`,
    });

    expect(atLimit.ok).toBe(true);
    expect(overLimit.ok).toBe(false);
    if (!overLimit.ok && !overLimit.result.ok) {
      expect(overLimit.result.fieldErrors?.reason).toEqual([
        "Reason must be 1,000 characters or fewer.",
      ]);
    }
  });

  it("outer-trims the required reason without changing internal whitespace", () => {
    const result = validateWaiverSubmission({
      placementId: props.placementId,
      reason: "  Approved   exception  ",
    });

    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.value.actionPayload).toEqual({
        placementId: props.placementId,
        reason: "Approved   exception",
      });
    }
  });
});

describe("WaivePaymentRequirementForm action contract", () => {
  it("submits only the exact accepted action fields and keeps amounts display-only", async () => {
    mocks.waive.mockResolvedValue({
      ok: true,
      message: "Payment requirement waived.",
      replayed: false,
      refreshRecommended: true,
    });
    const { container } = renderForm();
    setReason("  Approved exception  ");

    fireEvent.click(submitButton());
    await screen.findByText("Payment requirement waived.");

    expect(Object.keys(mocks.waive.mock.calls[0][0]).sort()).toEqual([
      "operationId",
      "placementId",
      "reason",
    ]);
    expect(mocks.waive.mock.calls[0][0]).toEqual({
      operationId: "00000000-0000-4000-8000-00000000c001",
      placementId: props.placementId,
      reason: "Approved exception",
    });
    expect(container.textContent).toContain("USD 100.00");
    expect(container.textContent).toContain("USD 25.00");
    expect(container.querySelector('input[inputmode="decimal"]')).toBeNull();
    expect(container.querySelector('input[type="number"]')).toBeNull();

    const payload = JSON.stringify(mocks.waive.mock.calls[0][0]);
    for (const forbidden of [
      "amount",
      "currency",
      "advertiser",
      "campaign",
      "requirementId",
      "organization",
      "role",
      "membership",
      "actor",
      "balance",
      "USD",
    ]) {
      expect(payload.toLowerCase()).not.toContain(forbidden.toLowerCase());
    }
  });

  it("renders the full-waiver meaning without receipt, refund, or readiness claims", () => {
    const { container } = renderForm();

    expect(container.textContent).toContain("satisfies the entire immutable payment requirement");
    expect(container.textContent).toContain("does not create receipt or cleared-payment evidence");
    expect(container.textContent).toContain("cannot be edited or partially applied");
    expect(container.querySelector('input[name*="amount" i]')).toBeNull();
    expect(container.textContent?.toLowerCase()).not.toContain("invoice forgiven");
    expect(container.textContent?.toLowerCase()).not.toContain("funds were refunded");
    expect(container.textContent?.toLowerCase()).not.toContain("campaign readiness");
  });

  it("keeps placement and operation ids out of visible and incidental DOM output", async () => {
    mocks.waive.mockResolvedValue({
      ok: false,
      message: "Retry the waiver.",
      refreshRecommended: false,
    });
    const { container } = renderForm();
    expect(container.innerHTML).not.toContain(props.placementId);

    setReason("Approved exception");
    fireEvent.click(submitButton());
    await screen.findByText("Retry the waiver.");

    expect(container.innerHTML).not.toContain(props.placementId);
    expect(container.innerHTML).not.toContain("00000000-0000-4000-8000-00000000c001");
    expect(container.querySelector('input[type="hidden"]')).toBeNull();
  });
});

describe("WaivePaymentRequirementForm retry and locking behavior", () => {
  it("generates on the first valid payload and reuses the operation id for exact and canonical-equivalent retries", async () => {
    const attemptRef = {
      current: null as { canonicalPayloadFingerprint: string; operationId: string } | null,
    };
    const lock = { current: false };
    const submit = vi.fn().mockResolvedValue({
      ok: false,
      message: "Retryable.",
      refreshRecommended: false,
    });

    for (const reason of ["Approved exception", "Approved exception", "  Approved exception  "]) {
      await performWaiverOperation({
        draft: { placementId: props.placementId, reason },
        lock,
        attemptRef,
        submit,
        createOperationId: mocks.randomUuid,
        refresh: mocks.refresh,
      });
    }

    expect(submit).toHaveBeenCalledTimes(3);
    expect(submit.mock.calls.map((call) => call[0].operationId)).toEqual([
      "00000000-0000-4000-8000-00000000c001",
      "00000000-0000-4000-8000-00000000c001",
      "00000000-0000-4000-8000-00000000c001",
    ]);
    expect(mocks.randomUuid).toHaveBeenCalledTimes(1);
  });

  it("generates a new operation id for a materially changed reason", () => {
    const first = resolveWaiverAttemptOperationId(
      { placementId: props.placementId, reason: "Approved exception" },
      null,
      () => "00000000-0000-4000-8000-00000000c001",
    );
    const changed = resolveWaiverAttemptOperationId(
      { placementId: props.placementId, reason: "Different exception" },
      {
        canonicalPayloadFingerprint: first.fingerprint,
        operationId: first.operationId,
      },
      () => "00000000-0000-4000-8000-00000000c002",
    );

    expect(changed.operationId).toBe("00000000-0000-4000-8000-00000000c002");
  });

  it("prevents same-tick duplicate submissions", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.waive.mockReturnValue(pending.promise);
    renderForm();
    setReason("Approved exception");

    await act(async () => {
      submitButton().click();
      submitButton().click();
    });

    expect(mocks.waive).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment requirement waived.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Payment requirement waived.");
  });

  it("preserves the operation id and permits retry after safe, malformed, and thrown failures", async () => {
    mocks.waive
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "unsafe", refreshRecommended: false, constraint: "secret" })
      .mockRejectedValueOnce(new Error("raw database failure"))
      .mockResolvedValueOnce({
        ok: true,
        message: "This payment requirement waiver was already recorded.",
        replayed: true,
        refreshRecommended: true,
      });
    const { container } = renderForm();
    setReason("Sensitive waiver reason");

    fireEvent.click(submitButton());
    await screen.findByText("Retryable.");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");
    expect(container.textContent).not.toContain("unsafe");
    expect(container.textContent).not.toContain("constraint");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("The payment requirement could not be waived.");
    expect(container.textContent).not.toContain("raw database failure");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("This payment requirement waiver was already recorded.");
    expect(mocks.waive.mock.calls.map((call) => call[0].operationId)).toEqual([
      "00000000-0000-4000-8000-00000000c001",
      "00000000-0000-4000-8000-00000000c001",
      "00000000-0000-4000-8000-00000000c001",
      "00000000-0000-4000-8000-00000000c001",
    ]);
    expect(screen.getByRole("status").textContent).not.toContain("Sensitive waiver reason");
    expect(reasonInput().value).toBe("");
  });

  it.each([
    ["first success", { ok: true, message: "Payment requirement waived.", replayed: false, refreshRecommended: true }],
    ["exact replay", { ok: true, message: "This payment requirement waiver was already recorded.", replayed: true, refreshRecommended: true }],
  ] as const)("treats %s as terminal and refreshes exactly once", async (_label, result) => {
    mocks.waive.mockResolvedValue(result);
    renderForm();
    setReason("Approved exception");

    fireEvent.click(submitButton());
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(reasonInput().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(submitButton());
    expect(mocks.waive).toHaveBeenCalledTimes(1);
    expect(mocks.randomUuid).toHaveBeenCalledTimes(1);
  });

  it("never refreshes after local, safe, malformed, or thrown failure", async () => {
    renderForm();
    fireEvent.click(submitButton());
    await screen.findByText("Enter a reason.");

    setReason("Approved exception");
    mocks.waive
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: true })
      .mockResolvedValueOnce(null)
      .mockRejectedValueOnce(new Error("boom"));

    fireEvent.click(submitButton());
    await screen.findByText("Retryable.");
    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");
    fireEvent.click(submitButton());
    await screen.findByText("The payment requirement could not be waived.");

    expect(mocks.refresh).not.toHaveBeenCalled();
  });

  it("preserves committed success when refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.waive.mockResolvedValue({
      ok: true,
      message: "Payment requirement waived.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    setReason("Approved exception");

    fireEvent.click(submitButton());
    await screen.findByText("Payment requirement waived.");

    expect(submitButton().disabled).toBe(true);
  });
});

describe("WaivePaymentRequirementForm strict result handling", () => {
  it.each([
    null,
    true,
    [],
    { ok: true, message: "unsafe", replayed: false, refreshRecommended: true, operationId: "secret" },
    { ok: false, message: "unsafe", refreshRecommended: false, sqlstate: "42501" },
  ])("rejects malformed or raw action result %#", async (rawResult) => {
    mocks.waive.mockResolvedValue(rawResult);
    const { container } = renderForm();
    setReason("Sensitive waiver reason");

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");

    expect(container.textContent).not.toContain("42501");
    expect(container.textContent).not.toContain("operationId");
    expect(screen.getByRole("alert").textContent).not.toContain("Sensitive waiver reason");
    expect(mocks.refresh).not.toHaveBeenCalled();
    expect(submitButton().disabled).toBe(false);
  });
});
