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
}));

vi.mock("@/app/actions", () => ({
  releaseCurrentArtworkVersionForPrint: mocks.release,
}));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mocks.refresh }),
}));

import {
  ArtworkPrintReadyForm,
  type ArtworkPrintReadyFormProps,
} from "./artwork-print-ready-form";

const placementId = "80000000-0000-4000-8000-000000000001";
const expectedVersionId = "83000000-0000-4000-8000-000000000001";
const secondPlacementId = "80000000-0000-4000-8000-000000000002";
const secondExpectedVersionId = "83000000-0000-4000-8000-000000000002";
const genericFailure = "The artwork could not be released as print ready.";

const defaultProps: ArtworkPrintReadyFormProps = {
  placementId,
  expectedVersionId,
  canReleaseForPrint: true,
  currentVersionLabel: "Version 2",
};

const initialSuccess = {
  ok: true,
  message: "Artwork was released as print ready.",
  artworkStatus: "print_ready",
  replayed: false,
  refreshRecommended: true,
} as const;
const replaySuccess = {
  ok: true,
  message: "This artwork was already released as print ready.",
  artworkStatus: "print_ready",
  replayed: true,
  refreshRecommended: true,
} as const;
const staleFailure = {
  ok: false,
  message: "The current artwork version could not be verified. Refresh the page and review the latest version.",
  refreshRecommended: true,
} as const;
const retryableFailure = {
  ok: false,
  message: "Review the print-ready release details.",
  refreshRecommended: false,
} as const;

function renderForm(overrides: Partial<ArtworkPrintReadyFormProps> = {}) {
  return render(<ArtworkPrintReadyForm {...defaultProps} {...overrides} />);
}

function releaseButton() {
  return screen.getByRole("button", {
    name: "Mark current version print ready",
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

describe("mounted print-ready release rendering", () => {
  it("renders the allowed panel accessibly", () => {
    renderForm();

    const group = screen.getByRole("group", {
      name: "Release current artwork for printing",
    });
    expect(within(group).getByText("Version 2")).toBeTruthy();
    expect(within(group).getByText(/marks the exact approved current version as print ready/i)).toBeTruthy();
    expect(within(group).getByText(/does not send files to a vendor or create a print order/i)).toBeTruthy();
    expect(within(group).getByText(/current immutable version/i)).toBeTruthy();
    expect(releaseButton().type).toBe("button");
    expect(screen.getByRole("status")).toBeTruthy();
    expectIdentifiersAbsent(document.body);
  });

  it("fails closed for denied configuration", () => {
    renderForm({ canReleaseForPrint: false });

    expect(screen.queryByRole("group", {
      name: "Release current artwork for printing",
    })).toBeNull();
    expect(screen.queryByRole("button")).toBeNull();
    expectIdentifiersAbsent(document.body);
  });

  it("escapes hostile display labels as text", () => {
    const hostileLabel = '<img src=x onerror="alert(1)"> Version 2';
    const { container } = renderForm({ currentVersionLabel: hostileLabel });

    expect(screen.getByText(hostileLabel)).toBeTruthy();
    expect(container.querySelector("img")).toBeNull();
    expectIdentifiersAbsent(document.body);
  });

  it("uses unique presentation IDs across multiple instances", () => {
    const { container } = render(
      <>
        <ArtworkPrintReadyForm {...defaultProps} />
        <ArtworkPrintReadyForm
          {...defaultProps}
          placementId={secondPlacementId}
          expectedVersionId={secondExpectedVersionId}
          currentVersionLabel="Version 3"
        />
      </>,
    );

    const groups = screen.getAllByRole("group", {
      name: "Release current artwork for printing",
    });
    expect(groups).toHaveLength(2);
    const describedBy = screen.getAllByRole("button").map((button) =>
      button.getAttribute("aria-describedby"),
    );
    expect(new Set(describedBy).size).toBe(2);
    expectIdentifiersAbsent(container);
  });
});

describe("mounted print-ready release payloads", () => {
  it("sends exactly the two-field release payload", async () => {
    mocks.release.mockResolvedValue(initialSuccess);
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText("Artwork was released as print ready.");

    expect(mocks.release).toHaveBeenCalledTimes(1);
    expect(mocks.release).toHaveBeenCalledWith({
      placementId,
      expectedVersionId,
    });
    expect(Object.keys(mocks.release.mock.calls[0][0]).sort()).toEqual([
      "expectedVersionId",
      "placementId",
    ]);
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("organization");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("membership");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("role");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("package");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("decision");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("releaseId");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("bucket");
    expect(JSON.stringify(mocks.release.mock.calls[0][0])).not.toContain("path");
    expectIdentifiersAbsent(document.body);
  });
});

describe("mounted print-ready release pending and locking", () => {
  it("locks keyboard, click, and independent-instance reentry synchronously", async () => {
    const firstPending = deferred<typeof initialSuccess>();
    mocks.release
      .mockReturnValueOnce(firstPending.promise)
      .mockResolvedValueOnce(initialSuccess);
    const user = userEvent.setup();
    render(
      <>
        <ArtworkPrintReadyForm {...defaultProps} />
        <ArtworkPrintReadyForm
          {...defaultProps}
          placementId={secondPlacementId}
          expectedVersionId={secondExpectedVersionId}
          currentVersionLabel="Version 3"
        />
      </>,
    );
    const buttons = screen.getAllByRole("button", {
      name: "Mark current version print ready",
    }) as HTMLButtonElement[];

    buttons[0].focus();
    await user.keyboard("{Enter}{Enter}");
    fireEvent.click(buttons[0]);
    buttons[0].click();
    fireEvent.keyDown(
      screen.getAllByRole("group", {
        name: "Release current artwork for printing",
      })[0],
      { key: "Enter", code: "Enter" },
    );

    expect(buttons[0].disabled).toBe(true);
    expect(screen.getByText("Releasing current artwork as print ready...")).toBeTruthy();
    expect(mocks.release).toHaveBeenCalledTimes(1);
    expect(mocks.refresh).not.toHaveBeenCalled();
    expectIdentifiersAbsent(document.body);

    fireEvent.click(buttons[1]);
    await screen.findByText("Artwork was released as print ready.");
    expect(mocks.release).toHaveBeenCalledTimes(2);
    expect(mocks.release.mock.calls[1][0]).toEqual({
      placementId: secondPlacementId,
      expectedVersionId: secondExpectedVersionId,
    });
    expect(buttons[1].disabled).toBe(true);

    await act(async () => {
      firstPending.resolve(initialSuccess);
      await firstPending.promise;
    });
    await waitFor(() => {
      expect(screen.getAllByText("Artwork was released as print ready.")).toHaveLength(2);
    });
  });
});

describe("mounted print-ready release terminal successes", () => {
  it.each([
    ["initial success", initialSuccess, "Artwork was released as print ready."],
    ["replay", replaySuccess, "This artwork was already released as print ready."],
  ] as const)("treats %s as terminal success", async (_label, result, message) => {
    mocks.release.mockResolvedValue(result);
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText(message);

    expect(releaseButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(releaseButton());
    releaseButton().click();
    expect(mocks.release).toHaveBeenCalledTimes(1);
    expect(document.body.textContent).not.toContain("print_ready_release_id");
    expectIdentifiersAbsent(document.body);
  });

  it.each([
    ["initial success", initialSuccess, "Artwork was released as print ready."],
    ["replay", replaySuccess, "This artwork was already released as print ready."],
  ] as const)("contains refresh exceptions after %s", async (_label, result, message) => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.release.mockResolvedValue(result);
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText(message);

    expect(releaseButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(releaseButton());
    expect(mocks.release).toHaveBeenCalledTimes(1);
    expectIdentifiersAbsent(document.body);
  });
});

describe("mounted print-ready release failures", () => {
  it("treats refresh-recommended failure as terminal", async () => {
    mocks.release.mockResolvedValue(staleFailure);
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText(staleFailure.message);

    expect(releaseButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(releaseButton());
    releaseButton().click();
    expect(mocks.release).toHaveBeenCalledTimes(1);
    expectIdentifiersAbsent(document.body);
  });

  it("contains refresh exceptions after authoritative failure", async () => {
    mocks.refresh.mockImplementation(() => {
      throw new Error("refresh failed");
    });
    mocks.release.mockResolvedValue(staleFailure);
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText(staleFailure.message);

    expect(releaseButton().disabled).toBe(true);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    fireEvent.click(releaseButton());
    expect(mocks.release).toHaveBeenCalledTimes(1);
    expectIdentifiersAbsent(document.body);
  });

  it("keeps retryable failures retryable without refreshing", async () => {
    mocks.release
      .mockResolvedValueOnce(retryableFailure)
      .mockResolvedValueOnce(initialSuccess);
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText(retryableFailure.message);

    expect(releaseButton().disabled).toBe(false);
    expect(mocks.refresh).not.toHaveBeenCalled();
    expectIdentifiersAbsent(document.body);

    fireEvent.click(releaseButton());
    await screen.findByText("Artwork was released as print ready.");
    expect(mocks.release).toHaveBeenCalledTimes(2);
    expect(mocks.refresh).toHaveBeenCalledTimes(1);
    expectIdentifiersAbsent(document.body);
  });
});

describe("mounted print-ready release unexpected and malformed results", () => {
  it.each([
    ["promise rejection", () => mocks.release.mockRejectedValue(new Error("secret database token"))],
    ["synchronous throw", () => mocks.release.mockImplementation(() => { throw new Error("secret database token"); })],
  ] as const)("turns %s into a generic retryable failure", async (_label, arrange) => {
    arrange();
    renderForm();

    fireEvent.click(releaseButton());
    await screen.findByText(genericFailure);

    expect(releaseButton().disabled).toBe(false);
    expect(mocks.refresh).not.toHaveBeenCalled();
    expect(document.body.textContent).not.toContain("secret database token");
    expectIdentifiersAbsent(document.body);

    mocks.release.mockResolvedValue(initialSuccess);
    fireEvent.click(releaseButton());
    await screen.findByText("Artwork was released as print ready.");
    expect(mocks.release).toHaveBeenCalledTimes(2);
  });

  it.each([
    ["null", null],
    ["array", []],
    ["primitive", "bad"],
    ["inherited record", Object.create({ ok: false, message: "Nope", refreshRecommended: false })],
    ["hostile descriptors and prototypes", {
      malformedVariants: [
        Object.defineProperties({}, {
          ok: { get: () => false, enumerable: true },
          message: { value: "Nope", enumerable: true },
          refreshRecommended: { value: false, enumerable: true },
        }),
        Object.defineProperties({}, {
          ok: { value: false, enumerable: true },
          message: {
            get: () => {
              throw new Error("secret message getter");
            },
            enumerable: true,
          },
          refreshRecommended: { value: false, enumerable: true },
        }),
        Object.defineProperties({}, {
          ok: { value: false, enumerable: true },
          message: { value: "Nope", enumerable: false },
          refreshRecommended: { value: false, enumerable: true },
        }),
        { ...retryableFailure, [Symbol("unexpected")]: "secret symbol" },
        Object.assign(Object.create({ polluted: true }), retryableFailure),
        { ...retryableFailure, artworkStatus: "print_ready" },
      ],
    }],
    ["extra field", { ...initialSuccess, releaseId: "release-1" }],
    ["missing field", { ok: true, message: "Artwork was released as print ready.", artworkStatus: "print_ready", refreshRecommended: true }],
    ["blank message", { ...initialSuccess, message: "   " }],
    ["wrong status", { ...initialSuccess, artworkStatus: "approved" }],
    ["malformed replay", { ...initialSuccess, replayed: "false" }],
    ["success without refresh", { ...initialSuccess, refreshRecommended: false }],
    ["malformed failure refresh", { ...retryableFailure, refreshRecommended: "false" }],
  ] as const)("turns malformed %s into a generic retryable failure", async (_label, result) => {
    const malformedVariants = (
      typeof result === "object"
      && result !== null
      && "malformedVariants" in result
    )
      ? result.malformedVariants
      : [result];

    for (const malformed of malformedVariants) {
      mocks.release
        .mockResolvedValueOnce(malformed)
        .mockResolvedValueOnce(initialSuccess);
      const view = renderForm();

      fireEvent.click(releaseButton());
      await screen.findByText(genericFailure);

      expect(releaseButton().disabled).toBe(false);
      expect(mocks.refresh).not.toHaveBeenCalled();
      expect(document.body.textContent).not.toContain("release-1");
      expect(document.body.textContent).not.toContain("secret message getter");
      expectIdentifiersAbsent(document.body);

      fireEvent.click(releaseButton());
      await screen.findByText("Artwork was released as print ready.");
      expect(mocks.release).toHaveBeenCalledTimes(2);
      expectIdentifiersAbsent(document.body);

      view.unmount();
      mocks.release.mockReset();
      mocks.refresh.mockReset();
    }
  });
});
