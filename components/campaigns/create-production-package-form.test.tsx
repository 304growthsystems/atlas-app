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
  createPackage: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  createCampaignProductionPackage: mocks.createPackage,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  CreateProductionPackageForm,
  type CreateProductionPackageFormProps,
} from "./create-production-package-form";

const campaignId = "50000000-0000-4000-8000-000000000001";
const secondCampaignId = "50000000-0000-4000-8000-000000000002";
const operationId = "70000000-0000-4000-8000-000000000001";
const secondOperationId = "70000000-0000-4000-8000-000000000002";

const success = {
  ok: true,
  message: "Production package created successfully.",
  replayed: false,
  refreshRecommended: true,
} as const;

const replaySuccess = {
  ok: true,
  message: "Production package was already created successfully.",
  replayed: true,
  refreshRecommended: true,
} as const;

const safeFailure = {
  ok: false,
  message: "Production specifications are invalid.",
  refreshRecommended: false,
} as const;

const malformedMessage = "Production package could not be created safely.";

const defaultProps: CreateProductionPackageFormProps = {
  campaignId,
  canCreate: true,
};

function renderForm(overrides: Partial<CreateProductionPackageFormProps> = {}) {
  return render(<CreateProductionPackageForm {...defaultProps} {...overrides} />);
}

function submitButton() {
  return screen.getByRole("button", {
    name: "Create production package",
  }) as HTMLButtonElement;
}

function requiredInputs() {
  return {
    finishedWidth: screen.getByRole("textbox", { name: /Finished width/i }),
    finishedHeight: screen.getByRole("textbox", { name: /Finished height/i }),
    bleed: screen.getByRole("textbox", { name: /^Bleed$/i }),
    safeMargin: screen.getByRole("textbox", { name: /Safe margin/i }),
    printedSides: screen.getByRole("textbox", { name: /Printed sides/i }),
    colorMode: screen.getByRole("textbox", { name: /Color mode/i }),
    minimumResolutionDpi: screen.getByRole("textbox", { name: /Minimum resolution DPI/i }),
    stockSubstrate: screen.getByRole("textbox", { name: /Stock\/substrate/i }),
    finishCoating: screen.getByRole("textbox", { name: /Finish\/coating/i }),
    dimensionUnit: screen.getByRole("combobox", { name: /Unit/i }),
  };
}

function optionalInputs() {
  return {
    outputProfile: screen.getByRole("textbox", { name: /Output\/ICC profile/i }),
    preferredPrintMethod: screen.getByRole("textbox", { name: /Preferred print method/i }),
    proofType: screen.getByRole("textbox", { name: /Proof type/i }),
    quantityTolerancePercent: screen.getByRole("textbox", { name: /Quantity tolerance %/i }),
    productionNotes: screen.getByRole("textbox", { name: /Printer-facing production notes/i }),
  };
}

function fillRequiredFields() {
  const fields = requiredInputs();
  fireEvent.change(fields.finishedWidth, { target: { value: "6.25" } });
  fireEvent.change(fields.finishedHeight, { target: { value: "9" } });
  fireEvent.change(fields.bleed, { target: { value: "0.125" } });
  fireEvent.change(fields.safeMargin, { target: { value: "0.25" } });
  fireEvent.change(fields.printedSides, { target: { value: "2" } });
  fireEvent.change(fields.colorMode, { target: { value: "CMYK" } });
  fireEvent.change(fields.minimumResolutionDpi, { target: { value: "300" } });
  fireEvent.change(fields.stockSubstrate, { target: { value: "100 lb gloss cover" } });
  fireEvent.change(fields.finishCoating, { target: { value: "Aqueous coating" } });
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

function expectIdentifiersAbsent(container: HTMLElement) {
  for (const identifier of [campaignId, secondCampaignId, operationId, secondOperationId]) {
    expect(container.textContent).not.toContain(identifier);
  }

  for (const element of container.querySelectorAll("*")) {
    for (const attribute of [...element.attributes]) {
      for (const identifier of [campaignId, secondCampaignId, operationId, secondOperationId]) {
        expect(attribute.value).not.toContain(identifier);
      }
    }
  }

  expect(container.querySelector('input[type="hidden"]')).toBeNull();
}

beforeEach(() => {
  mocks.createPackage.mockReset();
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

describe("create production package form", () => {
  it("renders all required and optional manufacturing fields without invented defaults", () => {
    renderForm();
    const required = requiredInputs();
    const optional = optionalInputs();

    expect(required.finishedWidth).toBeTruthy();
    expect(required.finishedHeight).toBeTruthy();
    expect(required.bleed).toBeTruthy();
    expect(required.safeMargin).toBeTruthy();
    expect(required.printedSides).toBeTruthy();
    expect(required.colorMode).toBeTruthy();
    expect(required.minimumResolutionDpi).toBeTruthy();
    expect(required.stockSubstrate).toBeTruthy();
    expect(required.finishCoating).toBeTruthy();
    expect((required.dimensionUnit as HTMLSelectElement).value).toBe("in");

    expect((optional.outputProfile as HTMLInputElement).value).toBe("");
    expect((optional.preferredPrintMethod as HTMLInputElement).value).toBe("");
    expect((optional.proofType as HTMLInputElement).value).toBe("");
    expect((optional.quantityTolerancePercent as HTMLInputElement).value).toBe("");
    expect((optional.productionNotes as HTMLTextAreaElement).value).toBe("");

    expect((required.finishedWidth as HTMLInputElement).value).toBe("");
    expect((required.bleed as HTMLInputElement).value).toBe("");
    expect((required.safeMargin as HTMLInputElement).value).toBe("");
    expect((required.stockSubstrate as HTMLInputElement).value).toBe("");
    expect((required.finishCoating as HTMLInputElement).value).toBe("");
  });

  it("does not submit invalid form data and does not generate operation id before first valid attempt", async () => {
    renderForm();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText("Review the production package details.");

    expect(mocks.createPackage).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();

    fillRequiredFields();
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(malformedMessage);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
  });

  it("submits only campaign id, operation id, and accepted specifications with decimals as strings", async () => {
    mocks.createPackage.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();
    const optional = optionalInputs();

    fireEvent.change(optional.outputProfile, { target: { value: "GRACoL" } });
    fireEvent.change(optional.preferredPrintMethod, { target: { value: "Offset" } });
    fireEvent.change(optional.proofType, { target: { value: "Contract proof" } });
    fireEvent.change(optional.quantityTolerancePercent, { target: { value: "5" } });
    fireEvent.change(optional.productionNotes, { target: { value: "Use press sheet 2." } });

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.createPackage).toHaveBeenCalledTimes(1);
    const payload = mocks.createPackage.mock.calls[0][0];
    expect(Object.keys(payload).sort()).toEqual([
      "campaignId",
      "operationId",
      "specifications",
    ]);
    expect(payload.campaignId).toBe(campaignId);
    expectCanonicalUuid(payload.operationId);
    expect(payload.specifications).toEqual({
      finishedWidth: "6.25",
      finishedHeight: "9",
      dimensionUnit: "in",
      bleed: "0.125",
      safeMargin: "0.25",
      printedSides: 2,
      colorMode: "CMYK",
      minimumResolutionDpi: 300,
      stockSubstrate: "100 lb gloss cover",
      finishCoating: "Aqueous coating",
      outputProfile: "GRACoL",
      preferredPrintMethod: "Offset",
      proofType: "Contract proof",
      quantityTolerancePercent: "5",
      productionNotes: "Use press sheet 2.",
    });
    expect(typeof payload.specifications.finishedWidth).toBe("string");
    expect(typeof payload.specifications.finishedHeight).toBe("string");
    expect(typeof payload.specifications.bleed).toBe("string");
    expect(typeof payload.specifications.safeMargin).toBe("string");
    expect(typeof payload.specifications.quantityTolerancePercent).toBe("string");
    expect(typeof payload.specifications.printedSides).toBe("number");
    expect(typeof payload.specifications.minimumResolutionDpi).toBe("number");
    expect(JSON.stringify(payload)).not.toContain("organization");
    expect(JSON.stringify(payload)).not.toContain("role");
    expect(JSON.stringify(payload)).not.toContain("membership");
    expect(JSON.stringify(payload)).not.toContain("release");
    expect(JSON.stringify(payload)).not.toContain("packageId");
    expect(JSON.stringify(payload)).not.toContain("manifest");
  });

  it("reuses the same operation id after safe failure, malformed result, and thrown error", async () => {
    mocks.createPackage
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
    const ids = mocks.createPackage.mock.calls.map((call) => call[0].operationId);
    expect(ids.every((id) => id === ids[0])).toBe(true);
    expect(document.body.textContent).not.toContain("secret");
  });

  it.each([
    ["first success", success],
    ["replay success", replaySuccess],
  ] as const)("treats %s as terminal and refreshes once", async (_label, result) => {
    mocks.createPackage.mockResolvedValue(result);
    renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(result.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(mocks.createPackage).toHaveBeenCalledTimes(1);
  });

  it("preserves committed success when refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.createPackage.mockResolvedValue(success);
    renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(submitButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
  });

  it("prevents same tick duplicate submits with a synchronous lock", async () => {
    const pending = deferred<typeof success>();
    mocks.createPackage.mockReturnValueOnce(pending.promise);
    const user = userEvent.setup();
    renderForm();
    fillRequiredFields();

    submitButton().focus();
    await user.keyboard("{Enter}");
    fireEvent.click(submitButton());
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);

    expect(mocks.createPackage).toHaveBeenCalledTimes(1);
    expect(submitButton().disabled).toBe(true);
    expect(screen.getByText("Creating production package...")).toBeTruthy();

    await act(async () => {
      pending.resolve(success);
      await pending.promise;
    });
    await screen.findByText(success.message);
  });

  it("uses a new operation identity only when the campaign id changes", async () => {
    mocks.createPackage
      .mockResolvedValueOnce(safeFailure)
      .mockResolvedValueOnce(success);
    const view = renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(safeFailure.message);

    view.rerender(
      <CreateProductionPackageForm campaignId={secondCampaignId} canCreate />,
    );
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(2);
    expect(mocks.createPackage.mock.calls[0][0].campaignId).toBe(campaignId);
    expect(mocks.createPackage.mock.calls[1][0].campaignId).toBe(secondCampaignId);
    expect(mocks.createPackage.mock.calls[0][0].operationId).not.toBe(
      mocks.createPackage.mock.calls[1][0].operationId,
    );
  });

  it("never renders operation ids or internal identifiers in the dom", async () => {
    mocks.createPackage
      .mockResolvedValueOnce(safeFailure)
      .mockResolvedValueOnce(success);
    const { container } = renderForm();
    fillRequiredFields();

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(safeFailure.message);
    expectIdentifiersAbsent(container);

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);
    expectIdentifiersAbsent(container);
  });

  it("disables submission when canCreate is false", () => {
    renderForm({ canCreate: false });
    expect(submitButton().disabled).toBe(true);

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(mocks.createPackage).not.toHaveBeenCalled();
  });
});
