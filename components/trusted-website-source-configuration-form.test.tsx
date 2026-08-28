import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("server-only", () => ({}));

import { TrustedWebsiteSourceConfigurationForm } from "./trusted-website-source-configuration-form";

const workspace = {
  targets: [{ key: `tsp1_${"a".repeat(64)}`, organizationName: "Fictional Client", routingOwnerName: "Morgan" }],
  clients: [],
  sources: [],
};

beforeEach(() => mocks.useActionState.mockReturnValue([{}, vi.fn(), false]));

describe("trusted Website source configuration form", () => {
  it("collects public-key and bounded policy inputs without private-key claims", () => {
    const html = renderToStaticMarkup(<TrustedWebsiteSourceConfigurationForm operationId="91000000-0000-4000-8000-000000000001" workspace={workspace} />);
    expect(html).toContain("Ed25519 public verification key");
    expect(html).toContain("Never enter a private signing key");
    expect(html).toContain("atlas.website-lead.v1");
    expect(html).toContain("Configure trusted source");
  });

  it("locks submission while pending", () => {
    mocks.useActionState.mockReturnValue([{}, vi.fn(), true]);
    const html = renderToStaticMarkup(<TrustedWebsiteSourceConfigurationForm operationId="91000000-0000-4000-8000-000000000001" workspace={workspace} />);
    expect(html).toContain("disabled");
    expect(html).toContain("Configuring…");
  });

  it("shows a newly returned source key exactly once with truthful delivery guidance", () => {
    const sourceKey = `wli1_${"d".repeat(64)}`;
    mocks.useActionState.mockReturnValue([{ success: true, message: "Configured", sourceKey }, vi.fn(), false]);
    const html = renderToStaticMarkup(<TrustedWebsiteSourceConfigurationForm operationId="91000000-0000-4000-8000-000000000001" workspace={workspace} />);
    expect(html).toContain(sourceKey);
    expect(html).toContain("will not be shown again");
    expect(html).toContain("not a private signing key");
  });
});
