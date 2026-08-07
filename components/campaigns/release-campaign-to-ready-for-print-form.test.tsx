// @vitest-environment jsdom

import {
  act,
  cleanup,
  fireEvent,
  render,
  screen,
  waitFor,
  within,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  release: vi.fn(),
  refresh: vi.fn(),
  randomUUID: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  releaseCampaignToReadyForPrint: mocks.release,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  ReleaseCampaignToReadyForPrintForm,
  type ReleaseCampaignToReadyForPrintFormProps,
} from "./release-campaign-to-ready-for-print-form";

const campaignId = "50000000-0000-4000-8000-000000000001";
const secondCampaignId = "50000000-0000-4000-8000-000000000002";
const operationId = "70000000-0000-4000-8000-000000000001";
const secondOperationId = "70000000-0000-4000-8000-000000000002";
const malformedMessage = "The campaign release could not be completed safely.";
const invalidCampaignMessage =
  "This campaign reference is invalid. Refresh the page and try again.";

const defaultProps: ReleaseCampaignToReadyForPrintFormProps = {
  campaignId,
  campaignName: "Spring Mailer",
};

const initialSuccess = {
  ok: true,
  message: "Campaign released and is ready for print.",
  replayed: false,
  refreshRecommended: true,
} as const;
const replaySuccess = {
  ok: true,
  message: "Campaign was already released successfully.",
  replayed: true,
  refreshRecommended: true,
} as const;
const retryableFailure = {
  ok: false,
  message: "Review the campaign release details.",
  refreshRecommended: false,
} as const;

function renderForm(
  overrides: Partial<ReleaseCampaignToReadyForPrintFormProps> = {},
) {
  return render(
    <ReleaseCampaignToReadyForPrintForm {...defaultProps} {...overrides} />,
  );
}

function releaseButton() {
  return screen.getByRole("button", {
    name: "Release campaign to production",
  }) as HTMLButtonElement;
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
  for (const identifier of [
    campaignId,
    secondCampaignId,
    operationId,
    secondOperationId,
  ]) {
    expect(container.textContent).not.toContain(identifier);
  }

  for (const element of container.querySelectorAll("*")) {
    for (const attribute of [...element.attributes]) {
      for (const identifier of [
        campaignId,
        secondCampaignId,
        operationId,
        secondOperationId,
      ]) {
        expect(attribute.value).not.toContain(identifier);
      }
    }
  }

  expect(container.querySelector('input[type="hidden"]')).toBeNull();
}

beforeEach(() => {
  mocks.release.mockReset();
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

describe("release campaign to ready for print form", () => {
  it("renders safe confirmation copy with the campaign name and without the campaign UUID", () => {
    const { container } = renderForm();

    const group = screen.getByRole("group", {
      name: "Release Spring Mailer to production",
    });
    expect(within(group).getByText(/mark the campaign ready for print/i)).toBeTruthy();
    expect(within(group).getByText(/authoritative server-side readiness checks/i)).toBeTruthy();
    expect(within(group).getByText(/immutable release evidence/i)).toBeTruthy();
    expectIdentifiersAbsent(container);
  });

  it("rejects an invalid campaign UUID locally and never invokes the action", async () => {
    renderForm({ campaignId: "not-a-uuid" });

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(invalidCampaignMessage);

    expect(mocks.release).not.toHaveBeenCalled();
    expect(mocks.randomUUID).not.toHaveBeenCalled();
  });

  it("submits only campaignId and operationId", async () => {
    mocks.release.mockResolvedValue(initialSuccess);
    renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(initialSuccess.message);

    expect(mocks.release).toHaveBeenCalledTimes(1);
    expect(mocks.release.mock.calls[0][0].campaignId).toBe(campaignId);
    expectCanonicalUuid(mocks.release.mock.calls[0][0].operationId);
    expect(Object.keys(mocks.release.mock.calls[0][0]).sort()).toEqual([
      "campaignId",
      "operationId",
    ]);
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("organization");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("role");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("membership");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("readiness");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("status");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("blocker");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("financial");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("artwork");
  });

  it("generates one operation ID on the first attempt and reuses it across safe failures", async () => {
    mocks.release
      .mockResolvedValueOnce(retryableFailure)
      .mockResolvedValueOnce(retryableFailure)
      .mockResolvedValueOnce(initialSuccess);
    renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(retryableFailure.message);
    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(retryableFailure.message);
    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(initialSuccess.message);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    const [firstOperationId, secondOperationId, thirdOperationId] =
      mocks.release.mock.calls.map((call) => call[0].operationId);
    expectCanonicalUuid(firstOperationId);
    expect(secondOperationId).toBe(firstOperationId);
    expect(thirdOperationId).toBe(firstOperationId);
  });

  it("reuses the operation ID across malformed and thrown failures", async () => {
    mocks.release
      .mockResolvedValueOnce(null)
      .mockRejectedValueOnce(new Error("secret database detail"))
      .mockResolvedValueOnce(initialSuccess);
    renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(malformedMessage);
    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(malformedMessage);
    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(initialSuccess.message);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(1);
    const [firstOperationId, secondOperationId, thirdOperationId] =
      mocks.release.mock.calls.map((call) => call[0].operationId);
    expectCanonicalUuid(firstOperationId);
    expect(secondOperationId).toBe(firstOperationId);
    expect(thirdOperationId).toBe(firstOperationId);
    expect(document.body.textContent).not.toContain("secret database detail");
  });

  it.each([
    ["initial success", initialSuccess.message, initialSuccess],
    ["replay success", replaySuccess.message, replaySuccess],
  ] as const)("treats %s as terminal and refreshes once", async (_label, message, result) => {
    mocks.release.mockResolvedValue(result);
    renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(message);

    expect(releaseButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    expect(mocks.release).toHaveBeenCalledTimes(1);
  });

  it("keeps success terminal even when router refresh throws", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.release.mockResolvedValue(initialSuccess);
    renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(initialSuccess.message);

    expect(releaseButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    expect(mocks.release).toHaveBeenCalledTimes(1);
  });

  it("prevents same-tick duplicate submits with a synchronous lock", async () => {
    const pending = deferred<typeof initialSuccess>();
    mocks.release.mockReturnValueOnce(pending.promise);
    const user = userEvent.setup();
    renderForm();

    releaseButton().focus();
    await user.keyboard("{Enter}");
    fireEvent.click(releaseButton());
    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);

    expect(mocks.release).toHaveBeenCalledTimes(1);
    expect(releaseButton().disabled).toBe(true);
    expect(screen.getByText("Releasing campaign to production...")).toBeTruthy();

    await act(async () => {
      pending.resolve(initialSuccess);
      await pending.promise;
    });
    await screen.findByText(initialSuccess.message);
  });

  it("renders only a generic safe message for malformed results and never renders raw fields", async () => {
    const malformedResults = [
      null,
      "bad",
      [],
      Object.create({ ok: false, message: "Nope", refreshRecommended: false }),
      Object.defineProperties({}, {
        ok: { get: () => false, enumerable: true },
        message: { value: "Nope", enumerable: true },
        refreshRecommended: { value: false, enumerable: true },
      }),
      { ...retryableFailure, extra: "secret" },
      { ok: true, message: initialSuccess.message, refreshRecommended: true },
      { ...initialSuccess, replayed: "false" },
      { ...retryableFailure, refreshRecommended: true },
      { ...retryableFailure, [Symbol("secret")]: "secret" },
    ];

    for (const malformed of malformedResults) {
      mocks.release.mockReset();
      mocks.refresh.mockReset();
      mocks.release
        .mockResolvedValueOnce(malformed)
        .mockResolvedValueOnce(initialSuccess);
      const view = renderForm();

      fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
      await screen.findByText(malformedMessage);

      expect(document.body.textContent).not.toContain("secret");
      expect(mocks.refresh).not.toHaveBeenCalled();

      fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
      await screen.findByText(initialSuccess.message);
      expectCanonicalUuid(mocks.release.mock.calls[0][0].operationId);
      expect(mocks.release.mock.calls[1][0].operationId).toBe(
        mocks.release.mock.calls[0][0].operationId,
      );

      view.unmount();
      mocks.randomUUID.mockReset();
      mocks.randomUUID
        .mockReturnValueOnce(operationId)
        .mockReturnValueOnce(secondOperationId);
      vi.spyOn(globalThis.crypto, "randomUUID").mockImplementation(mocks.randomUUID);
    }
  });

  it("uses a new operation identity after a campaign ID change", async () => {
    mocks.release
      .mockResolvedValueOnce(retryableFailure)
      .mockResolvedValueOnce(initialSuccess);
    const view = renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(retryableFailure.message);

    view.rerender(
      <ReleaseCampaignToReadyForPrintForm
        campaignId={secondCampaignId}
        campaignName="Summer Mailer"
      />,
    );

    await waitFor(() => {
      expect(screen.getByRole("group", {
        name: "Release Summer Mailer to production",
      })).toBeTruthy();
    });

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(initialSuccess.message);

    expect(mocks.randomUUID).toHaveBeenCalledTimes(2);
    expect(mocks.release.mock.calls[0][0].campaignId).toBe(campaignId);
    expect(mocks.release.mock.calls[1][0].campaignId).toBe(secondCampaignId);
    expectCanonicalUuid(mocks.release.mock.calls[0][0].operationId);
    expectCanonicalUuid(mocks.release.mock.calls[1][0].operationId);
    expect(mocks.release.mock.calls[1][0].operationId).not.toBe(
      mocks.release.mock.calls[0][0].operationId,
    );
  });

  it("keeps operation IDs out of the DOM across retries and success", async () => {
    mocks.release
      .mockResolvedValueOnce(retryableFailure)
      .mockResolvedValueOnce(initialSuccess);
    const { container } = renderForm();

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(retryableFailure.message);
    expectIdentifiersAbsent(container);

    fireEvent.submit(releaseButton().closest("form") as HTMLFormElement);
    await screen.findByText(initialSuccess.message);
    expectIdentifiersAbsent(container);
  });
});