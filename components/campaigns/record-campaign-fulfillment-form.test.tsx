// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  record: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  recordCampaignFulfillment: mocks.record,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { recordCampaignFulfillmentSchema } from "@/lib/validation";
import { RecordCampaignFulfillmentForm } from "./record-campaign-fulfillment-form";

const campaignId = "50000000-0000-4000-8000-000000000001";
const secondCampaignId = "50000000-0000-4000-8000-000000000002";
const operationId = "70000000-0000-4000-8000-000000000001";
const secondOperationId = "70000000-0000-4000-8000-000000000002";
const success = {
  ok: true,
  message: "Campaign fulfillment recorded.",
  replayed: false,
  refreshRecommended: true,
} as const;
const replaySuccess = { ...success, replayed: true } as const;
const failure = {
  ok: false,
  message: "Campaign fulfillment information is invalid.",
  refreshRecommended: false,
} as const;
const malformedMessage = "Campaign fulfillment could not be recorded safely.";

function renderForm(id = campaignId) {
  return render(<RecordCampaignFulfillmentForm campaignId={id} />);
}

function submitButton() {
  return screen.getByRole("button", { name: "Record fulfillment evidence" }) as HTMLButtonElement;
}

function fillRequiredFields() {
  fireEvent.change(screen.getByLabelText(/^Fulfillment type/), {
    target: { value: "mailed" },
  });
  fireEvent.change(screen.getByLabelText("Actual fulfillment date and time"), {
    target: { value: "2026-08-19T10:30" },
  });
  fireEvent.change(screen.getByRole("textbox", { name: "Confirmation source" }), {
    target: { value: "Printer confirmation" },
  });
  fireEvent.change(screen.getByLabelText(/^Evidence reference/), {
    target: { value: "MAIL-2048" },
  });
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

beforeEach(() => {
  mocks.record.mockReset();
  mocks.refresh.mockReset();
  mocks.randomUUID.mockReset();
  mocks.randomUUID.mockReturnValueOnce(operationId).mockReturnValueOnce(secondOperationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("record campaign fulfillment form", () => {
  it("renders accessible approved fields and no credential or hidden identifier fields", () => {
    const { container } = render(
      <RecordCampaignFulfillmentForm
        campaignId={campaignId}
        plannedPublicationDate="2026-08-20"
        plannedQuantity={2_500}
      />,
    );

    expect(screen.getByRole("group", { name: "Record mailing or publication" })).toBeTruthy();
    expect(screen.getByLabelText("Actual fulfillment date and time").getAttribute("step")).toBe("1");
    expect(screen.getByLabelText("Actual quantity (optional)")).toBeTruthy();
    expect(screen.getByLabelText(/^Schedule or quantity discrepancy note/)).toBeTruthy();
    expect(screen.getByText(/do not include passwords, access links, credentials/i)).toBeTruthy();
    expect(screen.getByText(/planned date: 2026-08-20.*planned quantity: 2,500/i)).toBeTruthy();
    expect(container.textContent).not.toContain(campaignId);
    expect(container.querySelector('input[type="hidden"]')).toBeNull();
    expect(container.querySelector('input[type="password"], input[type="url"]')).toBeNull();
    expect(screen.queryByLabelText(/^Password$|^Token$|^Secret$|^Account$/i)).toBeNull();
  });

  it("shows field-linked errors and does not consume an operation ID for invalid input", async () => {
    renderForm();
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);

    expect(await screen.findByText("Select mailed or published.")).toBeTruthy();
    expect(screen.getByText("Confirmation source is required.")).toBeTruthy();
    expect(screen.getByText("Evidence reference is required.")).toBeTruthy();
    expect(
      screen.getByLabelText(/^Fulfillment type/).getAttribute("aria-invalid"),
    ).toBe("true");
    expect(mocks.record).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();
  });

  it("requires an annotation when the actual date or quantity differs from plan", async () => {
    render(
      <RecordCampaignFulfillmentForm
        campaignId={campaignId}
        plannedPublicationDate="2026-08-20"
        plannedQuantity={2_500}
      />,
    );
    fillRequiredFields();
    fireEvent.change(screen.getByLabelText("Actual quantity (optional)"), {
      target: { value: "2499" },
    });
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(await screen.findByText(/discrepancy note is required/i)).toBeTruthy();
    expect(mocks.record).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();
  });

  it("normalizes text, converts time to explicit ISO, and submits only approved fields", async () => {
    mocks.record.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();
    fireEvent.change(screen.getByLabelText("Actual quantity (optional)"), {
      target: { value: "2500" },
    });
    fireEvent.change(screen.getByRole("textbox", { name: "Confirmation source" }), {
      target: { value: "  Ｐｒｉｎｔｅｒ  " },
    });
    fireEvent.change(screen.getByLabelText(/^Schedule or quantity discrepancy note/), {
      target: { value: "  Published one day later.  " },
    });

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    const payload = mocks.record.mock.calls[0][0];
    expect(Object.keys(payload).sort()).toEqual([
      "actualQuantity",
      "campaignId",
      "confirmationSource",
      "discrepancyNote",
      "evidenceReference",
      "fulfillmentKind",
      "occurredAt",
      "operationId",
    ]);
    expect(payload).toMatchObject({
      campaignId,
      operationId,
      fulfillmentKind: "mailed",
      actualQuantity: 2500,
      confirmationSource: "Printer",
      evidenceReference: "MAIL-2048",
      discrepancyNote: "Published one day later.",
    });
    expect(payload.occurredAt).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/);
    expect(JSON.stringify(payload)).not.toMatch(/organization|membership|role|submissionId|packageId/);
  });

  it("accepts exact Unicode code-point maxima and rejects one code point over", () => {
    const base = {
      campaignId,
      operationId,
      fulfillmentKind: "published",
      occurredAt: "2026-08-19T14:30:00.000Z",
      actualQuantity: null,
    } as const;

    expect(recordCampaignFulfillmentSchema.safeParse({
      ...base,
      confirmationSource: "😀".repeat(160),
      evidenceReference: "😀".repeat(500),
      discrepancyNote: "😀".repeat(2_000),
    }).success).toBe(true);
    expect(recordCampaignFulfillmentSchema.safeParse({
      ...base,
      confirmationSource: "😀".repeat(161),
      evidenceReference: "evidence",
      discrepancyNote: null,
    }).success).toBe(false);
    expect(recordCampaignFulfillmentSchema.safeParse({
      ...base,
      confirmationSource: "source",
      evidenceReference: "😀".repeat(501),
      discrepancyNote: null,
    }).success).toBe(false);
    expect(recordCampaignFulfillmentSchema.safeParse({
      ...base,
      confirmationSource: "source",
      evidenceReference: "evidence",
      discrepancyNote: "😀".repeat(2_001),
    }).success).toBe(false);
  });

  it("rejects unsafe evidence characters before creating retry identity", async () => {
    renderForm();
    fillRequiredFields();
    fireEvent.change(screen.getByLabelText(/^Evidence reference/), {
      target: { value: "<private-link>" },
    });

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(await screen.findByText("Remove unsupported characters.")).toBeTruthy();
    expect(mocks.record).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();
  });

  it("sends nullable optional fields when blank and rejects quantity bounds", async () => {
    mocks.record.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.record.mock.calls[0][0]).toMatchObject({
      actualQuantity: null,
      discrepancyNote: null,
    });

    expect(recordCampaignFulfillmentSchema.safeParse({
      ...mocks.record.mock.calls[0][0],
      actualQuantity: 10_000_001,
    }).success).toBe(false);
  });

  it("reuses one operation ID across action, malformed, and thrown failures", async () => {
    mocks.record
      .mockResolvedValueOnce(failure)
      .mockResolvedValueOnce({ ...failure, extra: "private" })
      .mockRejectedValueOnce(new Error("secret database detail"))
      .mockResolvedValueOnce(success);
    renderForm();
    fillRequiredFields();

    for (const message of [failure.message, malformedMessage, malformedMessage, success.message]) {
      fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
      await screen.findByText(message);
    }

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect(mocks.record.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationId,
      operationId,
      operationId,
      operationId,
    ]);
    expect(document.body.textContent).not.toMatch(/private|secret database detail/);
  });

  it.each([success, replaySuccess])("locks terminal success and refreshes", async (result) => {
    mocks.record.mockResolvedValue(result);
    renderForm();
    fillRequiredFields();
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(mocks.record).toHaveBeenCalledTimes(1);
  });

  it("prevents same-tick double submit", async () => {
    const pending = deferred<typeof success>();
    mocks.record.mockReturnValueOnce(pending.promise);
    const user = userEvent.setup();
    renderForm();
    fillRequiredFields();

    submitButton().focus();
    await user.keyboard("{Enter}");
    fireEvent.click(submitButton());
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);

    expect(mocks.record).toHaveBeenCalledTimes(1);
    expect(submitButton().disabled).toBe(true);
    await act(async () => {
      pending.resolve(success);
      await pending.promise;
    });
  });

  it("regenerates retry identity only after terminal success and a new campaign", async () => {
    mocks.record.mockResolvedValue(success);
    const view = renderForm();
    fillRequiredFields();
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    view.rerender(<RecordCampaignFulfillmentForm campaignId={secondCampaignId} />);
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.record.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationId,
      secondOperationId,
    ]);
  });
});
