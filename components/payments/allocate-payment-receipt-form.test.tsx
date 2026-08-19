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
  allocatePayment: vi.fn(),
  refresh: vi.fn(),
  randomUuid: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  allocatePaymentReceiptToPlacement: mocks.allocatePayment,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  AllocatePaymentReceiptForm,
  type AllocatePaymentReceiptFormProps,
  performAllocatePaymentReceiptOperation,
  resolveAllocationAttemptOperationId,
  validateAllocatePaymentReceiptSubmission,
} from "./allocate-payment-receipt-form";

const props = {
  receiptId: "00000000-0000-4000-8000-000000000601",
  advertiserName: "Atlas Dental",
  formattedRemainingAllocatable: "USD 40.00",
  receiptCleared: false,
  placementOptions: [
    {
      placementId: "00000000-0000-4000-8000-000000000101",
      campaignName: "Spring Campaign",
      slotIdentifier: "A-01",
      managementState: "unpaid" as const,
      formattedRequiredAmount: "USD 100.00",
      formattedNetClearedAmount: "USD 0.00",
    },
    {
      placementId: "00000000-0000-4000-8000-000000000102",
      campaignName: "Summer Campaign",
      slotIdentifier: "B-02",
      managementState: "partially_satisfied" as const,
      formattedRequiredAmount: "USD 120.00",
      formattedNetClearedAmount: "USD 20.00",
    },
  ],
};

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

function renderForm(overrides: Partial<AllocatePaymentReceiptFormProps> = {}) {
  return render(<AllocatePaymentReceiptForm {...props} {...overrides} />);
}

function setPlacement(value: string) {
  fireEvent.change(screen.getByRole("combobox", { name: /Placement requirement/i }), {
    target: { value },
  });
}

function setAmount(value: string) {
  fireEvent.change(screen.getByRole("textbox", { name: /Allocation amount/i }), {
    target: { value },
  });
}

function submitButton() {
  return screen.getByRole("button", { name: /allocate payment/i }) as HTMLButtonElement;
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

describe("AllocatePaymentReceiptForm rendering", () => {
  it("renders safe option labels, keeps placement ids only as option values, and omits receipt and operation ids", () => {
    const { container } = renderForm();

    const select = screen.getByRole("combobox", { name: /Placement requirement/i });
    expect(within(select).getByRole("option", { name: /Spring Campaign/i })).toBeTruthy();
    expect(within(select).getByRole("option", { name: /Summer Campaign/i })).toBeTruthy();
    expect(screen.queryByText(props.placementOptions[0].placementId)).toBeNull();

    const optionNodes = within(select).getAllByRole("option");
    expect(optionNodes[1].getAttribute("value")).toBe(props.placementOptions[0].placementId);
    expect(optionNodes[2].getAttribute("value")).toBe(props.placementOptions[1].placementId);
    expect(container.innerHTML).not.toContain(props.receiptId);
    expect(container.innerHTML).not.toContain("00000000-0000-4000-8000-00000000a001");
  });

  it("renders uncleared warning only when receipt is not cleared", () => {
    const { rerender } = renderForm({ receiptCleared: false });
    expect(screen.getByText("This allocation will not count toward payment satisfaction until the receipt is cleared.")).toBeTruthy();

    rerender(<AllocatePaymentReceiptForm {...props} receiptCleared={true} />);
    expect(screen.queryByText("This allocation will not count toward payment satisfaction until the receipt is cleared.")).toBeNull();
  });

  it("accepts only an eligible trusted initial Placement selection", () => {
    const { rerender } = renderForm({
      initialPlacementId: props.placementOptions[1].placementId,
    });
    expect((screen.getByRole("combobox", { name: /Placement requirement/i }) as HTMLSelectElement).value)
      .toBe(props.placementOptions[1].placementId);

    rerender(<AllocatePaymentReceiptForm
      {...props}
      initialPlacementId={props.placementOptions[0].placementId}
    />);
    expect((screen.getByRole("combobox", { name: /Placement requirement/i }) as HTMLSelectElement).value)
      .toBe(props.placementOptions[0].placementId);

    rerender(<AllocatePaymentReceiptForm
      {...props}
      initialPlacementId="00000000-0000-4000-8000-000000000999"
    />);
    expect((screen.getByRole("combobox", { name: /Placement requirement/i }) as HTMLSelectElement).value)
      .toBe("");
  });
});

describe("AllocatePaymentReceiptForm local validation", () => {
  it("rejects a blank placement locally", async () => {
    renderForm();
    setAmount("10.00");

    fireEvent.click(submitButton());
    await screen.findByText("Select a placement requirement.");
    expect(mocks.allocatePayment).not.toHaveBeenCalled();
  });

  it("rejects a blank amount locally", async () => {
    renderForm();
    setPlacement(props.placementOptions[0].placementId);

    fireEvent.click(submitButton());
    await screen.findByText("Enter an allocation amount.");
    expect(mocks.allocatePayment).not.toHaveBeenCalled();
  });

  it("validates canonical payload and does not perform browser money arithmetic", () => {
    const result = validateAllocatePaymentReceiptSubmission({
      receiptId: props.receiptId,
      placementId: ` ${props.placementOptions[0].placementId} `,
      allocatedAmount: " 001.20 ",
    });

    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.value.canonicalPayload).toEqual({
        receiptId: props.receiptId,
        placementId: props.placementOptions[0].placementId,
        allocatedAmount: "001.20",
      });
      expect(JSON.stringify(result.value.actionPayload)).not.toContain("120");
    }
  });
});

describe("AllocatePaymentReceiptForm submission behavior", () => {
  it("submits only accepted action input keys and never sends display-only values", async () => {
    mocks.allocatePayment.mockResolvedValue({
      ok: true,
      message: "Payment allocated to the placement.",
      replayed: false,
      refreshRecommended: true,
    });
    renderForm();
    setPlacement(props.placementOptions[0].placementId);
    setAmount(" 001.20 ");

    fireEvent.click(submitButton());
    await screen.findByText("Payment allocated to the placement.");

    expect(Object.keys(mocks.allocatePayment.mock.calls[0][0]).sort()).toEqual([
      "allocatedAmount",
      "operationId",
      "placementId",
      "receiptId",
    ]);
    expect(mocks.allocatePayment.mock.calls[0][0]).toMatchObject({
      receiptId: props.receiptId,
      placementId: props.placementOptions[0].placementId,
      allocatedAmount: "001.20",
    });
    const payload = JSON.stringify(mocks.allocatePayment.mock.calls[0][0]);
    expect(payload).not.toContain("advertiser");
    expect(payload).not.toContain("campaign");
    expect(payload).not.toContain("requirement");
    expect(payload).not.toContain("currency");
    expect(payload).not.toContain("organization");
    expect(payload).not.toContain("role");
    expect(payload).not.toContain("actor");
    expect(payload).not.toContain("membership");
    expect(payload).not.toContain("USD 40.00");
  });

  it("reuses operation id for exact and canonical-equivalent retries", async () => {
    const attemptRef = { current: null as { canonicalPayloadFingerprint: string; operationId: string } | null };
    const lock = { current: false };
    const submit = vi
      .fn()
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "Retryable.", refreshRecommended: false });

    await performAllocatePaymentReceiptOperation({
      draft: {
        receiptId: props.receiptId,
        placementId: props.placementOptions[0].placementId,
        allocatedAmount: "10.00",
      },
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000a001",
      refresh: mocks.refresh,
    });
    await performAllocatePaymentReceiptOperation({
      draft: {
        receiptId: props.receiptId,
        placementId: props.placementOptions[0].placementId,
        allocatedAmount: "10.00",
      },
      lock,
      attemptRef,
      submit,
      createOperationId: () => "00000000-0000-4000-8000-00000000a002",
      refresh: mocks.refresh,
    });
    await performAllocatePaymentReceiptOperation({
      draft: {
        receiptId: props.receiptId,
        placementId: ` ${props.placementOptions[0].placementId} `,
        allocatedAmount: " 10.00 ",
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

  it("generates a new operation id when placement or amount changes materially", () => {
    const first = resolveAllocationAttemptOperationId({
      receiptId: props.receiptId,
      placementId: props.placementOptions[0].placementId,
      allocatedAmount: "10.00",
    }, null, () => "00000000-0000-4000-8000-00000000a001");

    const changedPlacement = resolveAllocationAttemptOperationId({
      receiptId: props.receiptId,
      placementId: props.placementOptions[1].placementId,
      allocatedAmount: "10.00",
    }, {
      canonicalPayloadFingerprint: first.fingerprint,
      operationId: first.operationId,
    }, () => "00000000-0000-4000-8000-00000000a002");

    const changedAmount = resolveAllocationAttemptOperationId({
      receiptId: props.receiptId,
      placementId: props.placementOptions[1].placementId,
      allocatedAmount: "10.01",
    }, {
      canonicalPayloadFingerprint: changedPlacement.fingerprint,
      operationId: changedPlacement.operationId,
    }, () => "00000000-0000-4000-8000-00000000a003");

    expect(changedPlacement.operationId).toBe("00000000-0000-4000-8000-00000000a002");
    expect(changedAmount.operationId).toBe("00000000-0000-4000-8000-00000000a003");
  });

  it("prevents same-tick duplicate submit races", async () => {
    const pending = deferred<{
      ok: true;
      message: string;
      replayed: boolean;
      refreshRecommended: true;
    }>();
    mocks.allocatePayment.mockReturnValue(pending.promise);
    renderForm();
    setPlacement(props.placementOptions[0].placementId);
    setAmount("10.00");

    await act(async () => {
      submitButton().click();
      fireEvent.submit(submitButton().form as HTMLFormElement);
    });

    expect(mocks.allocatePayment).toHaveBeenCalledTimes(1);
    pending.resolve({
      ok: true,
      message: "Payment allocated to the placement.",
      replayed: false,
      refreshRecommended: true,
    });
    await screen.findByText("Payment allocated to the placement.");
  });

  it("allows retry after safe, malformed, and thrown failures", async () => {
    mocks.allocatePayment
      .mockResolvedValueOnce({ ok: false, message: "Review the financial transaction details.", refreshRecommended: false })
      .mockResolvedValueOnce({ ok: false, message: "unsafe", refreshRecommended: false, sqlstate: "23505" })
      .mockRejectedValueOnce(new Error("boom"))
      .mockResolvedValueOnce({ ok: true, message: "This payment allocation was already recorded.", replayed: true, refreshRecommended: true });

    const { container } = renderForm();
    setPlacement(props.placementOptions[0].placementId);
    setAmount("10.00");

    fireEvent.click(submitButton());
    await screen.findByText("Review the financial transaction details.");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("The payment action result could not be verified.");
    expect(screen.queryByText("unsafe")).toBeNull();
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("The payment could not be allocated.");
    expect(submitButton().disabled).toBe(false);

    fireEvent.click(submitButton());
    await screen.findByText("This payment allocation was already recorded.");
    expect(container.innerHTML).not.toContain(props.receiptId);
  });

  it.each([
    ["first success", { ok: true, message: "Payment allocated to the placement.", replayed: false, refreshRecommended: true }],
    ["replay success", { ok: true, message: "This payment allocation was already recorded.", replayed: true, refreshRecommended: true }],
  ] as const)("treats %s as terminal and refreshes once", async (_label, result) => {
    mocks.allocatePayment.mockResolvedValue(result);
    renderForm();
    setPlacement(props.placementOptions[0].placementId);
    setAmount("10.00");

    fireEvent.click(submitButton());
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(submitButton());
    expect(mocks.allocatePayment).toHaveBeenCalledTimes(1);
  });

  it("keeps success when refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.allocatePayment.mockResolvedValue({
      ok: true,
      message: "Payment allocated to the placement.",
      replayed: false,
      refreshRecommended: true,
    });

    renderForm();
    setPlacement(props.placementOptions[0].placementId);
    setAmount("10.00");

    fireEvent.click(submitButton());
    await screen.findByText("Payment allocated to the placement.");
    expect(submitButton().disabled).toBe(true);
  });
});
