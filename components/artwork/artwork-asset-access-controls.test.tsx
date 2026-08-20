// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  createAccess: vi.fn(),
}));

vi.mock("@/app/actions", () => ({
  createArtworkAssetAccess: mocks.createAccess,
}));

import {
  ArtworkAssetAccessControls,
  type ArtworkAssetAccessControlsProps,
} from "./artwork-asset-access-controls";

const placementId = "80000000-0000-4000-8000-000000000001";
const artworkAssetId = "82000000-0000-4000-8000-000000000001";
const secondPlacementId = "80000000-0000-4000-8000-000000000002";
const secondArtworkAssetId = "82000000-0000-4000-8000-000000000002";
const signedUrl =
  "https://storage.example.test/object?token=first-private-token";

const defaultProps: ArtworkAssetAccessControlsProps = {
  placementId,
  artworkAssetId,
  filename: "logo-final.png",
  mimeType: "image/png",
};

function renderControls(
  overrides: Partial<ArtworkAssetAccessControlsProps> = {},
) {
  return render(
    <ArtworkAssetAccessControls {...defaultProps} {...overrides} />,
  );
}

function success(
  effectiveAccessMode: "inline" | "download",
  url = signedUrl,
) {
  return {
    ok: true,
    message: "Secure artwork link created.",
    url,
    effectiveAccessMode,
    filename: "logo-final.png",
    mimeType: "image/png",
    expiresInSeconds: 60,
  } as const;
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

function expectIdentifiersAbsent(
  container: HTMLElement,
  identifiers: readonly string[],
) {
  for (const identifier of identifiers) {
    expect(container.textContent).not.toContain(identifier);
  }
  for (const element of container.querySelectorAll("*")) {
    for (const attribute of [...element.attributes]) {
      for (const identifier of identifiers) {
        expect(attribute.value).not.toContain(identifier);
      }
    }
  }
  expect(container.querySelector('input[type="hidden"]')).toBeNull();
  expect(container.querySelector("a")).toBeNull();
}

beforeEach(() => {
  vi.clearAllMocks();
  mocks.createAccess.mockReset();
  localStorage.clear();
  sessionStorage.clear();
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
  vi.unstubAllEnvs();
});

describe("mounted artwork asset access rendering", () => {
  it.each(["image/png", "image/jpeg", "image/webp", "application/pdf"])(
    "renders secure view and download controls for %s",
    (mimeType) => {
      renderControls({ mimeType });

      const group = screen.getByRole("group", {
        name: "Secure access for logo-final.png",
      });
      expect(
        within(group).getByRole("button", {
          name: "View logo-final.png securely",
        }),
      ).toBeTruthy();
      expect(
        within(group).getByRole("button", {
          name: "Download logo-final.png securely",
        }),
      ).toBeTruthy();
    },
  );

  it("renders download only for SVG and nothing for unsupported MIME", () => {
    const rendered = renderControls({
      filename: "vector.svg",
      mimeType: "image/svg+xml",
    });

    expect(
      screen.queryByRole("button", { name: /View vector\.svg securely/ }),
    ).toBeNull();
    expect(
      screen.getByRole("button", {
        name: "Download vector.svg securely",
      }),
    ).toBeTruthy();

    rendered.rerender(
      <ArtworkAssetAccessControls
        {...defaultProps}
        filename="notes.txt"
        mimeType="text/plain"
      />,
    );
    expect(screen.queryByRole("group")).toBeNull();
    expect(screen.queryByRole("button")).toBeNull();
  });

  it("uses unique presentation IDs without putting locators in the DOM", () => {
    render(
      <div>
        <ArtworkAssetAccessControls {...defaultProps} />
        <ArtworkAssetAccessControls
          placementId={secondPlacementId}
          artworkAssetId={secondArtworkAssetId}
          filename="proof.pdf"
          mimeType="application/pdf"
        />
      </div>,
    );

    const ids = [...document.querySelectorAll("[id]")].map(
      (element) => element.id,
    );
    expect(ids.length).toBeGreaterThan(0);
    expect(new Set(ids).size).toBe(ids.length);
    expectIdentifiersAbsent(document.body, [
      placementId,
      artworkAssetId,
      secondPlacementId,
      secondArtworkAssetId,
    ]);
  });
});

describe("mounted artwork asset access payload and pending state", () => {
  it.each([
    ["View logo-final.png securely", "inline"],
    ["Download logo-final.png securely", "download"],
  ] as const)("sends the exact %s payload", async (buttonName, accessMode) => {
    mocks.createAccess.mockResolvedValue(success(accessMode));
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      () => undefined,
    );
    renderControls();

    fireEvent.click(screen.getByRole("button", { name: buttonName }));
    await screen.findByText(
      accessMode === "inline"
        ? "Secure artwork link opened."
        : "Secure artwork download requested.",
    );

    expect(mocks.createAccess).toHaveBeenCalledTimes(1);
    expect(mocks.createAccess).toHaveBeenCalledWith({
      placementId,
      artworkAssetId,
      accessMode,
    });
    expect(Object.keys(mocks.createAccess.mock.calls[0][0]).sort()).toEqual([
      "accessMode",
      "artworkAssetId",
      "placementId",
    ]);
  });

  it("locks rapid view/download reentry, disables both controls, and retains no URL", async () => {
    const pending = deferred<ReturnType<typeof success>>();
    mocks.createAccess.mockReturnValue(pending.promise);
    renderControls();
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    }) as HTMLButtonElement;
    const download = screen.getByRole("button", {
      name: "Download logo-final.png securely",
    }) as HTMLButtonElement;

    act(() => {
      view.click();
      download.click();
      view.click();
    });

    expect(mocks.createAccess).toHaveBeenCalledTimes(1);
    expect(await screen.findByText("Creating secure artwork link...")).toBeTruthy();
    expect(view.disabled).toBe(true);
    expect(download.disabled).toBe(true);
    expect(document.body.textContent).not.toContain("token=");
    expect(document.querySelector("a")).toBeNull();

    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      () => undefined,
    );
    pending.resolve(success("inline"));
    await screen.findByText("Secure artwork link opened.");
    expect(view.disabled).toBe(false);
    expect(download.disabled).toBe(false);
  });

  it("keeps operation locks independent across asset-control instances", async () => {
    const firstPending = deferred<ReturnType<typeof success>>();
    mocks.createAccess
      .mockReturnValueOnce(firstPending.promise)
      .mockResolvedValueOnce(success("download"));
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      () => undefined,
    );
    render(
      <div>
        <ArtworkAssetAccessControls {...defaultProps} />
        <ArtworkAssetAccessControls
          placementId={secondPlacementId}
          artworkAssetId={secondArtworkAssetId}
          filename="proof.pdf"
          mimeType="application/pdf"
        />
      </div>,
    );

    fireEvent.click(
      screen.getByRole("button", { name: "View logo-final.png securely" }),
    );
    fireEvent.click(
      screen.getByRole("button", { name: "Download proof.pdf securely" }),
    );

    expect(mocks.createAccess).toHaveBeenCalledTimes(2);
    expect(
      await screen.findByText("Secure artwork download requested."),
    ).toBeTruthy();
    firstPending.resolve(success("inline"));
    expect(await screen.findByText("Secure artwork link opened.")).toBeTruthy();
  });
});

describe("mounted transient secure URL opening", () => {
  it("opens inline through one secured transient anchor, removes it, and requests a fresh URL later", async () => {
    const secondUrl =
      "https://storage.example.test/object?token=second-private-token";
    mocks.createAccess
      .mockResolvedValueOnce(success("inline", signedUrl))
      .mockResolvedValueOnce(success("inline", secondUrl));
    const clicked: HTMLAnchorElement[] = [];
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      function click(this: HTMLAnchorElement) {
        expect(document.body.contains(this)).toBe(true);
        clicked.push(this);
      },
    );
    renderControls();
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    }) as HTMLButtonElement;

    fireEvent.click(view);
    await screen.findByText("Secure artwork link opened.");
    expect(clicked).toHaveLength(1);
    expect(clicked[0].href).toBe(signedUrl);
    expect(clicked[0].target).toBe("_blank");
    expect(clicked[0].rel).toBe("noopener noreferrer");
    expect(clicked[0].referrerPolicy).toBe("no-referrer");
    expect(clicked[0].hasAttribute("download")).toBe(false);
    expect(document.body.contains(clicked[0])).toBe(false);
    expect(document.body.textContent).not.toContain(signedUrl);
    expect(document.querySelector(`a[href="${signedUrl}"]`)).toBeNull();
    expect(view.disabled).toBe(false);

    fireEvent.click(view);
    await act(async () => {
      await Promise.resolve();
    });
    expect(mocks.createAccess).toHaveBeenCalledTimes(2);
    expect(clicked).toHaveLength(2);
    expect(clicked[1].href).toBe(secondUrl);
    expect(document.body.contains(clicked[1])).toBe(false);
    expect(document.body.textContent).not.toContain(secondUrl);
  });

  it("uses download wording and no browser-controlled download attribute", async () => {
    mocks.createAccess.mockResolvedValue(success("download"));
    let clickedWithoutDownloadAttribute = false;
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      function click(this: HTMLAnchorElement) {
        clickedWithoutDownloadAttribute = !this.hasAttribute("download");
      },
    );
    renderControls();

    fireEvent.click(
      screen.getByRole("button", {
        name: "Download logo-final.png securely",
      }),
    );
    await screen.findByText("Secure artwork download requested.");

    expect(clickedWithoutDownloadAttribute).toBe(true);
    expect(document.querySelector("a")).toBeNull();
  });

  it("respects an inline request downgraded by the backend to download", async () => {
    mocks.createAccess.mockResolvedValue(success("download"));
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      () => undefined,
    );
    renderControls();

    fireEvent.click(
      screen.getByRole("button", { name: "View logo-final.png securely" }),
    );

    expect(
      await screen.findByText("Secure artwork download requested."),
    ).toBeTruthy();
    expect(screen.queryByText("Secure artwork link opened.")).toBeNull();
    expect(mocks.createAccess).toHaveBeenCalledWith({
      placementId,
      artworkAssetId,
      accessMode: "inline",
    });
  });

  it("permits a loopback HTTP Supabase URL from a production-built loopback app", async () => {
    vi.stubEnv("NODE_ENV", "production");
    const localUrl =
      "http://127.0.0.1:54321/storage/v1/object/sign/private?token=local";
    mocks.createAccess.mockResolvedValue(success("inline", localUrl));
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => undefined);
    renderControls();

    fireEvent.click(
      screen.getByRole("button", { name: "View logo-final.png securely" }),
    );
    await screen.findByText("Secure artwork link opened.");

    expect(click).toHaveBeenCalledTimes(1);
    expect(document.querySelector("a")).toBeNull();
  });
});

describe("mounted artwork asset access failures and retry", () => {
  it("preserves an exact safe action failure and permits retry", async () => {
    mocks.createAccess
      .mockResolvedValueOnce({
        ok: false,
        message: "You are no longer authorized to access this artwork.",
      })
      .mockResolvedValueOnce(success("download"));
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => undefined);
    renderControls();
    const download = screen.getByRole("button", {
      name: "Download logo-final.png securely",
    }) as HTMLButtonElement;

    fireEvent.click(download);
    expect(
      await screen.findByText(
        "You are no longer authorized to access this artwork.",
      ),
    ).toBeTruthy();
    expect(download.disabled).toBe(false);
    expect(click).not.toHaveBeenCalled();

    fireEvent.click(download);
    await screen.findByText("Secure artwork download requested.");
    expect(mocks.createAccess).toHaveBeenCalledTimes(2);
    expect(click).toHaveBeenCalledTimes(1);
  });

  it.each([
    ["rejected action", "reject"],
    ["missing URL", "missing"],
    ["malformed URL", "malformed"],
    ["empty URL", "empty"],
    ["non-string URL", "non-string"],
    ["javascript URL", "javascript"],
    ["data URL", "data"],
    ["file URL", "file"],
    ["protocol-relative URL", "protocol-relative"],
    ["remote HTTP URL", "remote-http"],
    ["localhost-lookalike HTTP URL", "localhost-lookalike"],
    ["credential-bearing HTTPS URL", "credentials"],
  ] as const)("fails safely for %s, restores controls, and permits retry", async (_label, kind) => {
    if (kind === "reject") {
      mocks.createAccess.mockRejectedValueOnce(
        new Error("raw transport and locator detail"),
      );
    } else {
      const urlByKind = {
        missing: undefined,
        malformed: "not-an-absolute-url",
        empty: "",
        "non-string": new URL(signedUrl),
        javascript: "javascript:alert(document.domain)",
        data: "data:text/html,private",
        file: "file:///private/artwork.png",
        "protocol-relative": "//storage.example.test/private?token=unsafe",
        "remote-http": "http://storage.example.test/private?token=unsafe",
        "localhost-lookalike":
          "http://localhost.attacker.example/private?token=unsafe",
        credentials:
          "https://user:password@storage.example.test/private?token=unsafe",
      } as const;
      mocks.createAccess.mockResolvedValueOnce({
        ...success("inline"),
        url: urlByKind[kind],
      });
    }
    mocks.createAccess.mockResolvedValueOnce(success("inline"));
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => undefined);
    renderControls();
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    }) as HTMLButtonElement;

    fireEvent.click(view);
    expect(await screen.findByText(GENERIC_FAILURE_TEXT)).toBeTruthy();
    expect(view.disabled).toBe(false);
    expect(click).not.toHaveBeenCalled();
    expect(document.body.textContent).not.toMatch(
      /raw transport|javascript:|data:text|token=unsafe/,
    );
    expect(document.querySelector("a")).toBeNull();

    fireEvent.click(view);
    await screen.findByText("Secure artwork link opened.");
    expect(mocks.createAccess).toHaveBeenCalledTimes(2);
    expect(click).toHaveBeenCalledTimes(1);
  });

  it("removes the transient anchor when click throws and permits retry", async () => {
    mocks.createAccess
      .mockResolvedValueOnce(success("inline"))
      .mockResolvedValueOnce(success("inline"));
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementationOnce(() => {
        throw new Error("browser click secret");
      })
      .mockImplementationOnce(() => undefined);
    renderControls();
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    }) as HTMLButtonElement;

    fireEvent.click(view);
    expect(await screen.findByText(GENERIC_FAILURE_TEXT)).toBeTruthy();
    expect(document.querySelector("a")).toBeNull();
    expect(document.body.textContent).not.toContain("browser click secret");
    expect(document.body.textContent).not.toContain(signedUrl);
    expect(view.disabled).toBe(false);

    fireEvent.click(view);
    await screen.findByText("Secure artwork link opened.");
    expect(click).toHaveBeenCalledTimes(2);
    expect(document.querySelector("a")).toBeNull();
  });

  it("fails safely when transient anchor creation throws and permits retry", async () => {
    mocks.createAccess
      .mockResolvedValueOnce(success("inline"))
      .mockResolvedValueOnce(success("inline"));
    renderControls();
    const createElement = vi.spyOn(document, "createElement");
    createElement.mockImplementationOnce(() => {
      throw new Error("browser element creation secret");
    });
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    }) as HTMLButtonElement;

    fireEvent.click(view);
    expect(await screen.findByText(GENERIC_FAILURE_TEXT)).toBeTruthy();
    expect(document.body.textContent).not.toContain(
      "browser element creation secret",
    );
    expect(document.body.textContent).not.toContain(signedUrl);
    expect(document.querySelector("a")).toBeNull();
    expect(view.disabled).toBe(false);

    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => undefined);
    fireEvent.click(view);
    await screen.findByText("Secure artwork link opened.");
    expect(click).toHaveBeenCalledTimes(1);
    expect(document.querySelector("a")).toBeNull();
  });

  it("removes an appended anchor when append throws and permits retry", async () => {
    mocks.createAccess
      .mockResolvedValueOnce(success("inline"))
      .mockResolvedValueOnce(success("inline"));
    const originalAppend = document.body.append.bind(document.body);
    vi.spyOn(document.body, "append").mockImplementationOnce(
      (...nodes: (Node | string)[]) => {
        originalAppend(...nodes);
        throw new Error("browser append secret");
      },
    );
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => undefined);
    renderControls();
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    }) as HTMLButtonElement;

    fireEvent.click(view);
    expect(await screen.findByText(GENERIC_FAILURE_TEXT)).toBeTruthy();
    expect(document.querySelector("a")).toBeNull();
    expect(document.body.textContent).not.toContain("browser append secret");
    expect(document.body.textContent).not.toContain(signedUrl);
    expect(view.disabled).toBe(false);

    fireEvent.click(view);
    await screen.findByText("Secure artwork link opened.");
    expect(click).toHaveBeenCalledTimes(1);
    expect(document.querySelector("a")).toBeNull();
  });

  it("falls back to parent removal when anchor.remove throws", async () => {
    mocks.createAccess.mockResolvedValue(success("inline"));
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      () => undefined,
    );
    vi.spyOn(HTMLAnchorElement.prototype, "remove").mockImplementationOnce(
      () => {
        throw new Error("browser removal secret");
      },
    );
    renderControls();

    fireEvent.click(
      screen.getByRole("button", { name: "View logo-final.png securely" }),
    );

    expect(await screen.findByText("Secure artwork link opened.")).toBeTruthy();
    expect(document.querySelector("a")).toBeNull();
    expect(document.body.textContent).not.toContain("browser removal secret");
    expect(document.body.textContent).not.toContain(signedUrl);
  });

  it("fails closed for an unexpected effective mode", async () => {
    mocks.createAccess.mockResolvedValue({
      ...success("inline"),
      effectiveAccessMode: "preview",
    });
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, "click")
      .mockImplementation(() => undefined);
    renderControls();

    fireEvent.click(
      screen.getByRole("button", { name: "View logo-final.png securely" }),
    );

    expect(await screen.findByText(GENERIC_FAILURE_TEXT)).toBeTruthy();
    expect(click).not.toHaveBeenCalled();
    expect(document.querySelector("a")).toBeNull();
  });
});

describe("mounted identifier and signed URL non-retention", () => {
  it("keeps locators and URLs out of DOM attributes, text, links, and browser storage across every lifecycle", async () => {
    const pending = deferred<ReturnType<typeof success>>();
    mocks.createAccess
      .mockReturnValueOnce(pending.promise)
      .mockResolvedValueOnce({
        ok: false,
        message: "The artwork asset is no longer available.",
      })
      .mockResolvedValueOnce(success("download"));
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(
      () => undefined,
    );
    renderControls();
    const identifiers = [placementId, artworkAssetId];
    const view = screen.getByRole("button", {
      name: "View logo-final.png securely",
    });
    const download = screen.getByRole("button", {
      name: "Download logo-final.png securely",
    });

    expectIdentifiersAbsent(document.body, identifiers);
    fireEvent.click(view);
    await screen.findByText("Creating secure artwork link...");
    expectIdentifiersAbsent(document.body, identifiers);

    pending.resolve(success("inline"));
    await screen.findByText("Secure artwork link opened.");
    expectIdentifiersAbsent(document.body, identifiers);
    expect(document.body.textContent).not.toContain(signedUrl);

    fireEvent.click(download);
    await screen.findByText("The artwork asset is no longer available.");
    expectIdentifiersAbsent(document.body, identifiers);

    fireEvent.click(download);
    await screen.findByText("Secure artwork download requested.");
    expectIdentifiersAbsent(document.body, identifiers);
    expect(document.body.textContent).not.toContain(signedUrl);
    expect(localStorage.length).toBe(0);
    expect(sessionStorage.length).toBe(0);
  });
});

const GENERIC_FAILURE_TEXT =
  "The secure artwork link could not be opened. Please try again.";
