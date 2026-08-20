// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  create: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  createCampaignRenewalOpportunity: mocks.create,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { StartRenewalFollowUp } from "./start-renewal-follow-up";

const candidateKey = `ccn1_${"a".repeat(64)}`;
const operationId = "70000000-0000-4000-8000-000000000001";
const secondOperationId = "70000000-0000-4000-8000-000000000002";
const success = {
  ok: true,
  message: "Renewal follow-up started.",
  replayed: false,
  refreshRecommended: true,
} as const;
const failure = {
  ok: false,
  message: "The renewal candidate changed. Refresh the page and try again.",
  refreshRecommended: false,
} as const;

function renderForm(key = candidateKey) {
  return render(
    <StartRenewalFollowUp
      candidateKey={key}
      advertiserName="Atlas Dental"
      sourceCampaignName="Summer Guide"
    />,
  );
}

function followUpInput() {
  return screen.getByLabelText("Next follow-up date") as HTMLInputElement;
}

function submitButton() {
  return screen.getByRole("button", { name: "Start renewal follow-up" }) as HTMLButtonElement;
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => { resolve = resolvePromise; });
  return { promise, resolve };
}

beforeEach(() => {
  mocks.create.mockReset();
  mocks.refresh.mockReset();
  mocks.randomUUID.mockReset();
  mocks.randomUUID.mockReturnValueOnce(operationId).mockReturnValueOnce(secondOperationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("start renewal follow-up", () => {
  it("renders business context without identifiers or hidden authority fields", () => {
    const { container } = renderForm();
    expect(screen.getByText(/Atlas Dental after Summer Guide/)).toBeTruthy();
    expect(container.textContent).not.toContain(candidateKey);
    expect(container.querySelector('input[type="hidden"]')).toBeNull();
  });

  it("submits exactly candidate, operation, and follow-up date", async () => {
    mocks.create.mockResolvedValue(success);
    renderForm();
    fireEvent.change(followUpInput(), { target: { value: "2026-08-25" } });
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.create).toHaveBeenCalledWith({
      candidateKey,
      operationId,
      nextFollowUpOn: "2026-08-25",
    });
    expect(Object.keys(mocks.create.mock.calls[0][0]).sort()).toEqual([
      "candidateKey",
      "nextFollowUpOn",
      "operationId",
    ]);
  });

  it("reuses operation identity for same-input retry and rotates it after a date change", async () => {
    mocks.create
      .mockResolvedValueOnce(failure)
      .mockResolvedValueOnce(failure)
      .mockResolvedValueOnce(success);
    renderForm();
    fireEvent.change(followUpInput(), { target: { value: "2026-08-25" } });

    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(failure.message);
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(failure.message);
    fireEvent.change(followUpInput(), { target: { value: "2026-08-26" } });
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.create.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationId,
      operationId,
      secondOperationId,
    ]);
  });

  it("blocks same-tick double submission", async () => {
    const pending = deferred<typeof success>();
    mocks.create.mockReturnValueOnce(pending.promise);
    const user = userEvent.setup();
    renderForm();
    fireEvent.change(followUpInput(), { target: { value: "2026-08-25" } });

    submitButton().focus();
    await user.keyboard("{Enter}");
    fireEvent.click(submitButton());
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);

    expect(mocks.create).toHaveBeenCalledTimes(1);
    expect(submitButton().disabled).toBe(true);
    await act(async () => {
      pending.resolve(success);
      await pending.promise;
    });
  });

  it("locks authoritative success even if refresh throws", async () => {
    mocks.create.mockResolvedValue(success);
    mocks.refresh.mockImplementation(() => { throw new Error("refresh failure"); });
    renderForm();
    fireEvent.change(followUpInput(), { target: { value: "2026-08-25" } });
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(submitButton().disabled).toBe(true);
    fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
    expect(mocks.create).toHaveBeenCalledTimes(1);
  });

  it("redacts malformed and thrown action results while retaining retry identity", async () => {
    mocks.create
      .mockResolvedValueOnce({ ...failure, details: "private SQL" })
      .mockRejectedValueOnce(new Error("database secret"))
      .mockResolvedValueOnce(success);
    renderForm();
    fireEvent.change(followUpInput(), { target: { value: "2026-08-25" } });

    for (let attempt = 0; attempt < 3; attempt += 1) {
      fireEvent.submit(submitButton().closest("form") as HTMLFormElement);
      await screen.findByText(attempt === 2 ? success.message : "Renewal follow-up could not be started safely.");
    }

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect(document.body.textContent).not.toMatch(/private SQL|database secret/);
  });
});
