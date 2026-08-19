// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  complete: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  completeCampaignCloseout: mocks.complete,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import { CompleteCampaignCloseoutForm } from "./complete-campaign-closeout-form";

const campaignId = "50000000-0000-4000-8000-000000000001";
const secondCampaignId = "50000000-0000-4000-8000-000000000002";
const operationId = "70000000-0000-4000-8000-000000000001";
const secondOperationId = "70000000-0000-4000-8000-000000000002";
const success = {
  ok: true,
  message: "Campaign closeout completed.",
  replayed: false,
  refreshRecommended: true,
} as const;
const failure = {
  ok: false,
  message: "Campaign closeout requirements are not complete.",
  refreshRecommended: false,
} as const;
const malformedMessage = "Campaign closeout could not be completed safely.";

function completeButton() {
  return screen.getByRole("button", { name: "Complete campaign" }) as HTMLButtonElement;
}

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((resolvePromise) => {
    resolve = resolvePromise;
  });
  return { promise, resolve };
}

beforeEach(() => {
  mocks.complete.mockReset();
  mocks.refresh.mockReset();
  mocks.randomUUID.mockReset();
  mocks.randomUUID.mockReturnValueOnce(operationId).mockReturnValueOnce(secondOperationId);
  vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("complete campaign closeout form", () => {
  it("renders safe closeout copy without identifiers or extra fields", () => {
    const { container } = render(
      <CompleteCampaignCloseoutForm
        campaignId={campaignId}
        confirmedPlacementCount={2}
      />,
    );

    expect(screen.getByRole("group", { name: "Complete campaign closeout" })).toBeTruthy();
    expect(screen.getByText(/prior production evidence remains immutable/i)).toBeTruthy();
    expect(screen.getByText(/close 2 confirmed placements/i)).toBeTruthy();
    expect(container.textContent).not.toContain(campaignId);
    expect(container.querySelector("input, textarea, select")).toBeNull();
  });

  it("rejects an invalid campaign before creating an operation", async () => {
    render(<CompleteCampaignCloseoutForm campaignId="not-a-uuid" />);
    fireEvent.submit(completeButton().closest("form") as HTMLFormElement);

    expect(await screen.findByText(/campaign reference is invalid/i)).toBeTruthy();
    expect(mocks.complete).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();
  });

  it("submits exactly campaignId and operationId", async () => {
    mocks.complete.mockResolvedValue(success);
    render(<CompleteCampaignCloseoutForm campaignId={campaignId} />);
    fireEvent.submit(completeButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(mocks.complete).toHaveBeenCalledWith({ campaignId, operationId });
    expect(Object.keys(mocks.complete.mock.calls[0][0]).sort()).toEqual([
      "campaignId",
      "operationId",
    ]);
    expect(JSON.stringify(mocks.complete.mock.calls[0][0])).not.toMatch(
      /organization|membership|role|status|evidence|submission/,
    );
  });

  it("reuses operation identity across safe, malformed, and thrown failures", async () => {
    mocks.complete
      .mockResolvedValueOnce(failure)
      .mockResolvedValueOnce({ ...failure, extra: "private" })
      .mockRejectedValueOnce(new Error("secret database detail"))
      .mockResolvedValueOnce(success);
    render(<CompleteCampaignCloseoutForm campaignId={campaignId} />);

    for (const message of [failure.message, malformedMessage, malformedMessage, success.message]) {
      fireEvent.submit(completeButton().closest("form") as HTMLFormElement);
      await screen.findByText(message);
    }

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    expect(mocks.complete.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationId,
      operationId,
      operationId,
      operationId,
    ]);
    expect(document.body.textContent).not.toMatch(/private|secret database detail/);
  });

  it("locks terminal success, refreshes, and uses a new ID for a later campaign", async () => {
    mocks.complete.mockResolvedValue(success);
    const view = render(<CompleteCampaignCloseoutForm campaignId={campaignId} />);
    fireEvent.submit(completeButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);

    expect(completeButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.submit(completeButton().closest("form") as HTMLFormElement);
    expect(mocks.complete).toHaveBeenCalledTimes(1);

    view.rerender(<CompleteCampaignCloseoutForm campaignId={secondCampaignId} />);
    fireEvent.submit(completeButton().closest("form") as HTMLFormElement);
    await screen.findByText(success.message);
    expect(mocks.complete.mock.calls.map((call) => call[0].operationId)).toEqual([
      operationId,
      secondOperationId,
    ]);
  });

  it("prevents same-tick double submit", async () => {
    const pending = deferred<typeof success>();
    mocks.complete.mockReturnValueOnce(pending.promise);
    const user = userEvent.setup();
    render(<CompleteCampaignCloseoutForm campaignId={campaignId} />);

    completeButton().focus();
    await user.keyboard("{Enter}");
    fireEvent.click(completeButton());
    fireEvent.submit(completeButton().closest("form") as HTMLFormElement);

    expect(mocks.complete).toHaveBeenCalledTimes(1);
    expect(completeButton().disabled).toBe(true);
    expect(screen.getByText("Completing campaign closeout...")).toBeTruthy();
    await act(async () => {
      pending.resolve(success);
      await pending.promise;
    });
  });
});
