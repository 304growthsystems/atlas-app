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
  review: vi.fn(),
  refresh: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  reviewCurrentArtworkVersion: mocks.review,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  ArtworkReviewForm,
  performArtworkReviewOperation,
  type ArtworkReviewDecision,
  type ArtworkReviewFormProps,
} from "./artwork-review-form";

const placementId = "80000000-0000-4000-8000-000000000001";
const expectedVersionId = "83000000-0000-4000-8000-000000000001";
const secondPlacementId = "80000000-0000-4000-8000-000000000002";
const secondExpectedVersionId = "83000000-0000-4000-8000-000000000002";

const defaultProps: ArtworkReviewFormProps = {
  placementId,
  expectedVersionId,
  canRequestRevision: true,
  canApprove: true,
  currentVersionLabel: "Version 2",
};

function renderForm(overrides: Partial<ArtworkReviewFormProps> = {}) {
  return render(<ArtworkReviewForm {...defaultProps} {...overrides} />);
}

function success(decision: ArtworkReviewDecision, replayed = false) {
  const isRevision = decision === "request_revision";
  return {
    ok: true,
    message: replayed
      ? isRevision
        ? "This artwork revision request was already recorded."
        : "This artwork approval was already recorded."
      : isRevision
        ? "Artwork revision was requested."
        : "Artwork was approved.",
    decision,
    artworkStatus: isRevision ? "revision_required" : "approved",
    replayed,
    refreshRecommended: true,
  } as const;
}

const staleFailure = {
  ok: false,
  message: "This artwork version is no longer current. Refresh the page and review the latest version.",
  refreshRecommended: true,
} as const;
const retryableFailure = {
  ok: false,
  message: "Revision notes are required and must be 2,000 characters or fewer.",
  refreshRecommended: false,
} as const;

function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (reason?: unknown) => void;
  const promise = new Promise<T>((resolvePromise, rejectPromise) => {
    resolve = resolvePromise;
    reject = rejectPromise;
  });
  return { promise, resolve, reject };
}

function notesBox() {
  return screen.getByRole("textbox", { name: "Review notes" }) as HTMLTextAreaElement;
}

function revisionButton() {
  return screen.getByRole("button", { name: "Request revision" }) as HTMLButtonElement;
}

function approvalButton() {
  return screen.getByRole("button", { name: "Approve current version" }) as HTMLButtonElement;
}

function expectReviewControlsDisabled() {
  expect(notesBox().disabled).toBe(true);
  expect(revisionButton().disabled).toBe(true);
  expect(approvalButton().disabled).toBe(true);
}

function expectReviewControlsEnabled() {
  expect(notesBox().disabled).toBe(false);
  expect(revisionButton().disabled).toBe(false);
  expect(approvalButton().disabled).toBe(false);
}

function setNotes(value: string) {
  fireEvent.change(notesBox(), { target: { value } });
}

function expectIdentifiersAbsent(container: HTMLElement) {
  for (const identifier of [
    placementId,
    expectedVersionId,
    secondPlacementId,
    secondExpectedVersionId,
  ]) {
    expect(container.textContent).not.toContain(identifier);
  }

  for (const element of container.querySelectorAll("*")) {
    for (const attribute of [...element.attributes]) {
      for (const identifier of [
        placementId,
        expectedVersionId,
        secondPlacementId,
        secondExpectedVersionId,
      ]) {
        expect(attribute.value).not.toContain(identifier);
      }
    }
  }

  expect(container.querySelector('input[type="hidden"]')).toBeNull();
  expect(localStorage.length).toBe(0);
  expect(sessionStorage.length).toBe(0);
}

beforeEach(() => {
  vi.clearAllMocks();
  localStorage.clear();
  sessionStorage.clear();
});

afterEach(() => {
  cleanup();
});

describe("mounted artwork review rendering", () => {
  it("renders revision-only controls accessibly without approval", () => {
    renderForm({ canApprove: false });

    const group = screen.getByRole("group", {
      name: "Review current artwork",
    });
    expect(within(group).getByText("Version 2")).toBeTruthy();
    expect(within(group).getByRole("button", { name: "Request revision" })).toBeTruthy();
    expect(within(group).queryByRole("button", { name: "Approve current version" })).toBeNull();
    expect(within(group).getByRole("textbox", { name: "Review notes" })).toBeTruthy();
    expect(within(group).getByText(/The server applies a 2,000-code-point limit after normalization\./)).toBeTruthy();
    expectIdentifiersAbsent(document.body);
  });

  it("renders Owner or Administrator controls with both decisions", () => {
    const hostileLabel = '<img src=x onerror="alert(1)"> Version 2';
    const { container } = renderForm({ currentVersionLabel: hostileLabel });

    expect(revisionButton()).toBeTruthy();
    expect(approvalButton()).toBeTruthy();
    expect(screen.getByRole("status")).toBeTruthy();
    expect(screen.getByText(hostileLabel)).toBeTruthy();
    expect(container.querySelector("img")).toBeNull();
    expectIdentifiersAbsent(document.body);
  });

  it("fails closed when no review action is permitted", () => {
    renderForm({ canRequestRevision: false, canApprove: false });

    expect(screen.queryByRole("group", { name: "Review current artwork" })).toBeNull();
    expect(screen.queryByRole("button")).toBeNull();
    expectIdentifiersAbsent(document.body);
  });
});

describe("mounted artwork review payloads", () => {
  it.each([
    ["revision", "request_revision", "Request revision"],
    ["approval", "approve", "Approve current version"],
  ] as const)("sends the exact four-field %s payload", async (_label, decision, buttonName) => {
    const rawNotes = "  \tKeep the headline\nunchanged \u{1F600} e\u0301  ";
    mocks.review.mockResolvedValue(success(decision));
    renderForm();
    setNotes(rawNotes);

    fireEvent.click(screen.getByRole("button", { name: buttonName }));
    await screen.findByText(success(decision).message);

    expect(mocks.review).toHaveBeenCalledTimes(1);
    expect(mocks.review).toHaveBeenCalledWith({
      placementId,
      expectedVersionId,
      decision,
      notes: rawNotes,
    });
    expect(Object.keys(mocks.review.mock.calls[0][0]).sort()).toEqual([
      "decision",
      "expectedVersionId",
      "notes",
      "placementId",
    ]);
    expect(JSON.stringify(mocks.review.mock.calls[0][0])).not.toContain("organization");
    expect(JSON.stringify(mocks.review.mock.calls[0][0])).not.toContain("membership");
    expect(JSON.stringify(mocks.review.mock.calls[0][0])).not.toContain("role");
    expect(JSON.stringify(mocks.review.mock.calls[0][0])).not.toContain("package");
    expect(JSON.stringify(mocks.review.mock.calls[0][0])).not.toContain("status");
    expectIdentifiersAbsent(document.body);
  });

  it("sends blank approval notes without rewriting them", async () => {
    mocks.review.mockResolvedValue(success("approve"));
    renderForm();

    fireEvent.click(approvalButton());
    await screen.findByText("Artwork was approved.");

    expect(mocks.review).toHaveBeenCalledWith({
      placementId,
      expectedVersionId,
      decision: "approve",
      notes: "",
    });
  });

  it("does not submit either decision when Enter is pressed in the textarea", () => {
    renderForm();
    setNotes("Keep this line\nand this line.");

    fireEvent.keyDown(notesBox(), { key: "Enter", code: "Enter" });
    fireEvent.keyPress(notesBox(), { key: "Enter", code: "Enter" });
    fireEvent.keyUp(notesBox(), { key: "Enter", code: "Enter" });

    expect(mocks.review).not.toHaveBeenCalled();
  });
});

describe("mounted artwork review pending and locking", () => {
  it.each([
    ["revision", "Request revision", "Requesting artwork revision..."],
    ["approval", "Approve current version", "Approving current artwork..."],
  ] as const)("disables all controls while %s is pending", async (_label, buttonName, pendingMessage) => {
    const pending = deferred<ReturnType<typeof success>>();
    mocks.review.mockReturnValue(pending.promise);
    renderForm();
    setNotes("  Pending notes stay unchanged \u{1F600}  ");

    act(() => {
      screen.getByRole("button", { name: buttonName }).click();
    });

    expect(mocks.review).toHaveBeenCalledTimes(1);
    expect(await screen.findByText(pendingMessage)).toBeTruthy();
    expectReviewControlsDisabled();
    expect(notesBox().value).toBe("  Pending notes stay unchanged \u{1F600}  ");
    expectIdentifiersAbsent(document.body);

    pending.resolve(success(buttonName === "Request revision" ? "request_revision" : "approve"));
    await screen.findByRole("status");
  });

  it("prevents rapid same-button, cross-button, and pending reentry calls", async () => {
    const pending = deferred<ReturnType<typeof success>>();
    mocks.review.mockReturnValue(pending.promise);
    renderForm();

    act(() => {
      revisionButton().click();
      revisionButton().click();
      approvalButton().click();
    });

    expect(mocks.review).toHaveBeenCalledTimes(1);
    expect(mocks.review.mock.calls[0][0].decision).toBe("request_revision");
    pending.resolve(success("request_revision"));
    await screen.findByText("Artwork revision was requested.");
  });

  it("keeps operation locks independent across component instances", async () => {
    const firstPending = deferred<ReturnType<typeof success>>();
    mocks.review
      .mockReturnValueOnce(firstPending.promise)
      .mockResolvedValueOnce(success("approve"));
    render(
      <div>
        <ArtworkReviewForm {...defaultProps} />
        <ArtworkReviewForm
          {...defaultProps}
          placementId={secondPlacementId}
          expectedVersionId={secondExpectedVersionId}
          currentVersionLabel="Version 3"
        />
      </div>,
    );

    fireEvent.click(screen.getAllByRole("button", { name: "Request revision" })[0]);
    fireEvent.click(screen.getAllByRole("button", { name: "Approve current version" })[1]);

    expect(mocks.review).toHaveBeenCalledTimes(2);
    expect(mocks.review.mock.calls[1][0]).toMatchObject({
      placementId: secondPlacementId,
      expectedVersionId: secondExpectedVersionId,
      decision: "approve",
    });
    const textAreaIds = screen.getAllByRole("textbox").map((element) => element.id);
    expect(new Set(textAreaIds).size).toBe(textAreaIds.length);
    firstPending.resolve(success("request_revision"));
    await screen.findByText("Artwork revision was requested.");
    expectIdentifiersAbsent(document.body);
  });

  it("guards direct operation reentry with one synchronous lock", async () => {
    const pending = deferred<ReturnType<typeof success>>();
    const lock = { current: false };
    const review = vi.fn().mockReturnValue(pending.promise);

    const first = performArtworkReviewOperation({
      placementId,
      expectedVersionId,
      decision: "request_revision",
      notes: "Needs crop marks",
      lock,
      review,
      refresh: mocks.refresh,
    });
    const second = await performArtworkReviewOperation({
      placementId,
      expectedVersionId,
      decision: "approve",
      notes: "Opposing decision",
      lock,
      review,
      refresh: mocks.refresh,
    });

    expect(second).toEqual({ started: false });
    expect(review).toHaveBeenCalledTimes(1);
    pending.resolve(success("request_revision"));
    await first;
  });
});

describe("mounted artwork review terminal success", () => {
  it.each([
    ["revision initial", "request_revision", false, "Artwork revision was requested."],
    ["revision replay", "request_revision", true, "This artwork revision request was already recorded."],
    ["approval initial", "approve", false, "Artwork was approved."],
    ["approval replay", "approve", true, "This artwork approval was already recorded."],
  ] as const)("handles %s as terminal success", async (_label, decision, replayed, message) => {
    mocks.review.mockResolvedValue(success(decision, replayed));
    renderForm();

    fireEvent.click(decision === "request_revision" ? revisionButton() : approvalButton());
    expect(await screen.findByText(message)).toBeTruthy();

    expectReviewControlsDisabled();
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(decision === "request_revision" ? approvalButton() : revisionButton());
    expect(mocks.review).toHaveBeenCalledTimes(1);
    expectIdentifiersAbsent(document.body);
  });
});

describe("mounted artwork review failures", () => {
  it("treats refresh-recommended failure as terminal stale state", async () => {
    mocks.review.mockResolvedValue(staleFailure);
    renderForm();

    fireEvent.click(revisionButton());
    expect(await screen.findByText(staleFailure.message)).toBeTruthy();

    expectReviewControlsDisabled();
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(approvalButton());
    expect(mocks.review).toHaveBeenCalledTimes(1);
    expectIdentifiersAbsent(document.body);
  });

  it("keeps a validated terminal result locked when router refresh throws", async () => {
    mocks.review.mockResolvedValue(success("approve"));
    mocks.refresh.mockImplementationOnce(() => {
      throw new Error("unexpected refresh failure");
    });
    renderForm();

    fireEvent.click(approvalButton());
    expect(await screen.findByText("Artwork was approved.")).toBeTruthy();

    expectReviewControlsDisabled();
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(revisionButton());
    expect(mocks.review).toHaveBeenCalledTimes(1);
  });

  it("keeps retryable safe failure editable with notes preserved", async () => {
    mocks.review
      .mockResolvedValueOnce(retryableFailure)
      .mockResolvedValueOnce(success("request_revision"));
    renderForm();
    const rawNotes = "   ";
    setNotes(rawNotes);

    fireEvent.click(revisionButton());
    expect(await screen.findByText(retryableFailure.message)).toBeTruthy();

    expectReviewControlsEnabled();
    expect(notesBox().value).toBe(rawNotes);
    expect(mocks.refresh).not.toHaveBeenCalled();

    setNotes("Please replace the logo.");
    fireEvent.click(revisionButton());
    await screen.findByText("Artwork revision was requested.");
    expect(mocks.review).toHaveBeenCalledTimes(2);
  });

  it.each([
    ["rejected promise", () => Promise.reject(new Error("ARTWORK_REVIEW_STATE_CONFLICT"))],
    ["malformed result", { ok: true, message: { unsafe: true } }],
    ["contradictory decision", { ...success("approve"), decision: "request_revision" }],
    ["contradictory status", { ...success("approve"), artworkStatus: "revision_required" }],
    ["invalid replay value", { ...success("approve"), replayed: "false" }],
    ["success without refresh recommendation", { ...success("approve"), refreshRecommended: false }],
    ["failure with malformed message", { ok: false, message: "", refreshRecommended: false }],
  ])("turns %s into a generic retryable failure", async (_label, result) => {
    mocks.review.mockReset();
    if (typeof result === "function") {
      mocks.review.mockReturnValueOnce(result()).mockResolvedValueOnce(success("approve"));
    } else {
      mocks.review.mockResolvedValueOnce(result).mockResolvedValueOnce(success("approve"));
    }
    renderForm();
    setNotes("Raw notes 😀");

    fireEvent.click(approvalButton());
    expect(await screen.findByText("The artwork review could not be completed.")).toBeTruthy();

    expectReviewControlsEnabled();
    expect(notesBox().value).toBe("Raw notes 😀");
    expect(mocks.refresh).not.toHaveBeenCalled();
    expectIdentifiersAbsent(document.body);

    fireEvent.click(approvalButton());
    await screen.findByText("Artwork was approved.");
    expect(mocks.review).toHaveBeenCalledTimes(2);
  });

  it("rejects arrays, inherited fields, accessors, symbols, and contradictory extra fields", async () => {
    const inherited = Object.create(success("approve"));
    const arrayResult = Object.assign([], success("approve"));
    const accessor = {
      ...success("approve"),
      get message() {
        throw new Error("secret getter failure");
      },
    };
    const extraField = {
      ...success("approve"),
      raw_database_error: "ARTWORK_REVIEW_STATE_CONFLICT",
    };
    const symbolField = {
      ...success("approve"),
      [Symbol("unexpected")]: "unsafe",
    };

    for (const malformed of [
      inherited,
      arrayResult,
      accessor,
      symbolField,
      extraField,
    ]) {
      mocks.review.mockResolvedValueOnce(malformed);
      const view = renderForm();

      fireEvent.click(approvalButton());
      expect(await screen.findByText("The artwork review could not be completed.")).toBeTruthy();
      expectReviewControlsEnabled();
      expect(mocks.refresh).not.toHaveBeenCalled();
      expect(document.body.textContent).not.toContain("secret getter failure");
      expect(document.body.textContent).not.toContain("ARTWORK_REVIEW_STATE_CONFLICT");

      view.unmount();
    }
  });
});

describe("mounted artwork review code-point ceiling", () => {
  it.each([
    ["2,000 BMP characters", "a".repeat(2_000), false],
    ["2,001 BMP characters", "a".repeat(2_001), true],
    ["2,000 astral characters", "😀".repeat(2_000), false],
    ["2,001 astral characters", "😀".repeat(2_001), true],
  ])("counts %s with Unicode code points", (_label, value, disabled) => {
    mocks.review.mockResolvedValue(success("request_revision"));
    renderForm();

    setNotes(value);

    expect(screen.getByText(`${Array.from(value).length} out of 2,000 characters`)).toBeTruthy();
    expect(revisionButton().disabled).toBe(disabled);
    expect(approvalButton().disabled).toBe(disabled);
    fireEvent.click(revisionButton());
    expect(mocks.review).toHaveBeenCalledTimes(disabled ? 0 : 1);
  });

  it("counts combining marks separately and restores controls below the ceiling", () => {
    renderForm();
    const combiningSequence = "e\u0301";

    setNotes(combiningSequence.repeat(1_001));
    expect(screen.getByText("2002 out of 2,000 characters")).toBeTruthy();
    expect(revisionButton().disabled).toBe(true);
    expect(approvalButton().disabled).toBe(true);
    expect(notesBox().disabled).toBe(false);
    expect(mocks.review).not.toHaveBeenCalled();

    setNotes(combiningSequence.repeat(1_000));
    expect(screen.getByText("2000 out of 2,000 characters")).toBeTruthy();
    expect(revisionButton().disabled).toBe(false);
    expect(approvalButton().disabled).toBe(false);
  });

  it("applies the ceiling after server-equivalent whitespace normalization without rewriting notes", () => {
    mocks.review.mockResolvedValue(success("request_revision"));
    renderForm();
    const normalizedNotes = "a".repeat(2_000);
    const rawNotes = `\uFEFF ${normalizedNotes}\u3000`;

    setNotes(`\uFEFF${normalizedNotes}a\u3000`);

    expect(screen.getByText("2001 out of 2,000 characters")).toBeTruthy();
    expect(revisionButton().disabled).toBe(true);
    expect(approvalButton().disabled).toBe(true);
    expect(mocks.review).not.toHaveBeenCalled();

    setNotes(rawNotes);

    expect(screen.getByText("2000 out of 2,000 characters")).toBeTruthy();
    expect(revisionButton().disabled).toBe(false);
    fireEvent.click(revisionButton());
    expect(mocks.review).toHaveBeenCalledWith(expect.objectContaining({
      notes: rawNotes,
    }));
  });
});
