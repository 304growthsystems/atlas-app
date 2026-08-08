// @vitest-environment jsdom

import {
  act,
  cleanup,
  fireEvent,
  render,
  screen,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  submitToPrinter: vi.fn(),
  transitionCampaign: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  submitCampaignToPrinter: mocks.submitToPrinter,
  transitionCampaign: mocks.transitionCampaign,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  SubmitCampaignToPrinterForm,
  type SubmitCampaignToPrinterFormProps,
} from "./submit-campaign-to-printer-form";

const campaignId = "50000000-0000-4000-8000-000000000001";
const secondCampaignId = "50000000-0000-4000-8000-000000000002";
const operationId = "70000000-0000-4000-8000-000000000001";
const secondOperationId = "70000000-0000-4000-8000-000000000002";

const success = {
  ok: true,
  message: "Campaign submitted to printer successfully.",
  replayed: false,
  refreshRecommended: true,
} as const;

const replaySuccess = {
  ok: true,
  message: "Campaign was already submitted to the printer successfully.",
  replayed: true,
  refreshRecommended: true,
} as const;

const safeFailure = {
  ok: false,
  message: "Printer submission information is invalid.",
  refreshRecommended: false,
} as const;

const malformedMessage = "Printer submission could not be completed safely.";

const defaultProps: SubmitCampaignToPrinterFormProps = {
  campaignId,
  canSubmit: true,
};

function renderForm(overrides: Partial<SubmitCampaignToPrinterFormProps> = {}) {
  return render(<SubmitCampaignToPrinterForm {...defaultProps} {...overrides} />);
}

function submitButton() {
  return screen.getByRole("button", { name: "Submit to printer" }) as HTMLButtonElement;
}

function fillRequiredFields() {
  fireEvent.change(screen.getByRole("textbox", { name: /Printer name/i }), {
    target: { value: "Atlas Print House" },
  });
  fireEvent.change(screen.getByRole("combobox", { name: /Submission method/i }), {
    target: { value: "secure_file_transfer" },
  });
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (reason?: unknown) => void;
  const promise = new Promise<T>((resolvePromise, rejectPromise) => {
    resolve = resolvePromise;
    reject = rejectPromise;
  });
  return { promise, resolve, reject };
}

function expectCanonicalUuid(value: string) {
  expect(value).toMatch(
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
  );
}

beforeEach(() => {
  mocks.submitToPrinter.mockReset();
  mocks.transitionCampaign.mockReset();
  mocks.refresh.mockReset();
  mocks.randomUUID.mockReset();
  mocks.randomUUID
    .mockReturnValueOnce(operationId)
    .mockReturnValueOnce(secondOperationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("submit campaign to printer form", () => {
  it("renders exactly the four accepted submission methods and no extra credential fields", () => {
    renderForm();

    const options = Array.from(
      screen
        .getByRole("combobox", { name: /Submission method/i })
        .querySelectorAll("option"),
    ).map((option) => ({
      label: option.textContent,
      value: option.getAttribute("value"),
    }));

    expect(options).toEqual([
      { label: "Select method", value: "" },
      { label: "Email", value: "email" },
      { label: "Printer portal", value: "printer_portal" },
      { label: "Secure file transfer", value: "secure_file_transfer" },
      { label: "Other", value: "other" },
    ]);

    expect(screen.queryByLabelText(/email address/i)).toBeNull();
    expect(screen.queryByLabelText(/url/i)).toBeNull();
    expect(screen.queryByLabelText(/account number/i)).toBeNull();
    expect(screen.queryByLabelText(/credentials/i)).toBeNull();
    expect(screen.queryByLabelText(/printer contact/i)).toBeNull();
    expect(screen.queryByLabelText(/billing/i)).toBeNull();
  });

  it("requires printer name and method before generating an operation id", async () => {
    renderForm();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText("Printer submission information is invalid.");

    expect(mocks.submitToPrinter).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();
  });

  it("submits only accepted printer handoff input shape", async () => {
    mocks.submitToPrinter.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();
    fireEvent.change(
      screen.getByRole("textbox", { name: /External printer\/job reference/i }),
      { target: { value: "JOB-2048" } },
    );

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.submitToPrinter).toHaveBeenCalledTimes(1);
    const payload = mocks.submitToPrinter.mock.calls[0][0];
    expect(Object.keys(payload).sort()).toEqual([
      "campaignId",
      "externalReference",
      "operationId",
      "printerName",
      "submissionMethod",
    ]);
    expect(payload).toEqual({
      campaignId,
      operationId,
      submissionMethod: "secure_file_transfer",
      printerName: "Atlas Print House",
      externalReference: "JOB-2048",
    });
    expectCanonicalUuid(payload.operationId);
    expect(JSON.stringify(payload)).not.toContain("organization");
    expect(JSON.stringify(payload)).not.toContain("role");
    expect(JSON.stringify(payload)).not.toContain("package");
    expect(JSON.stringify(payload)).not.toContain("release");
    expect(JSON.stringify(payload)).not.toContain("status");
    expect(mocks.transitionCampaign).not.toHaveBeenCalled();
  });

  it("reuses operation id across safe, malformed, and thrown failures", async () => {
    mocks.submitToPrinter
      .mockResolvedValueOnce(safeFailure)
      .mockResolvedValueOnce({ ok: false, message: "Nope", refreshRecommended: false, extra: "x" })
      .mockRejectedValueOnce(new Error("secret"))
      .mockResolvedValueOnce(success);

    renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(safeFailure.message);

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(malformedMessage);

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(malformedMessage);

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    const ids = mocks.submitToPrinter.mock.calls.map((call) => call[0].operationId);
    expect(ids.every((id) => id === ids[0])).toBe(true);
    expect(document.body.textContent).not.toContain("secret");
  });

  it.each([
    ["first success", success],
    ["replay success", replaySuccess],
  ] as const)("treats %s as terminal and refreshes once", async (_label, result) => {
    mocks.submitToPrinter.mockResolvedValue(result);
    renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(mocks.submitToPrinter).toHaveBeenCalledTimes(1);
  });

  it("preserves terminal success if refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.submitToPrinter.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("prevents same-tick duplicate submits with sync lock", async () => {
    const pending = deferred<typeof success>();
    mocks.submitToPrinter.mockReturnValueOnce(pending.promise);
    const user = userEvent.setup();
    renderForm();
    fillRequiredFields();

    submitButton().focus();
    await user.keyboard("{Enter}");
    fireEvent.click(submitButton());
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);

    expect(mocks.submitToPrinter).toHaveBeenCalledTimes(1);
    expect(submitButton().disabled).toBe(true);
    expect(screen.getByText("Submitting campaign to printer...")).toBeTruthy();

    await act(async () => {
      pending.resolve(success);
      await pending.promise;
    });
    await screen.findByText(success.message);
  });

  it("uses a new operation identity only when campaign id changes", async () => {
    mocks.submitToPrinter
      .mockResolvedValueOnce(safeFailure)
      .mockResolvedValueOnce(success);
    const view = renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(safeFailure.message);

    view.rerender(<SubmitCampaignToPrinterForm campaignId={secondCampaignId} canSubmit />);
    fireEvent.change(screen.getByRole("textbox", { name: /Printer name/i }), {
      target: { value: "Atlas Print House" },
    });
    fireEvent.change(screen.getByRole("combobox", { name: /Submission method/i }), {
      target: { value: "email" },
    });

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(2);
    expect(mocks.submitToPrinter.mock.calls[0][0].campaignId).toBe(campaignId);
    expect(mocks.submitToPrinter.mock.calls[1][0].campaignId).toBe(secondCampaignId);
    expect(mocks.submitToPrinter.mock.calls[0][0].operationId).not.toBe(
      mocks.submitToPrinter.mock.calls[1][0].operationId,
    );
  });

  it("keeps optional external reference nullable when blank", async () => {
    mocks.submitToPrinter.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();
    fireEvent.change(
      screen.getByRole("textbox", { name: /External printer\/job reference/i }),
      { target: { value: "   " } },
    );

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.submitToPrinter.mock.calls[0][0].externalReference).toBeNull();
  });

  it("disables submission when canSubmit is false", () => {
    renderForm({ canSubmit: false });
    expect(submitButton().disabled).toBe(true);

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(mocks.submitToPrinter).not.toHaveBeenCalled();
  });
});
