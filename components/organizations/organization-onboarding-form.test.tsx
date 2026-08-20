import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({ useActionState: vi.fn() }));

vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useActionState: mocks.useActionState };
});
vi.mock("@/app/actions", () => ({ createOrganization: vi.fn() }));

import { OrganizationOnboardingForm } from "./organization-onboarding-form";

describe("OrganizationOnboardingForm", () => {
  beforeEach(() => vi.clearAllMocks());

  it("requires an explicit Organization name and IANA timezone without authority fields", () => {
    mocks.useActionState.mockReturnValue([{}, vi.fn(), false]);
    const html = renderToStaticMarkup(<OrganizationOnboardingForm />);

    expect(html).toContain('name="name"');
    expect(html).toContain('name="timezone"');
    expect(html.match(/required=""/g)).toHaveLength(2);
    expect(html).not.toContain('name="organizationId"');
    expect(html).not.toContain('name="role"');
    expect(html).not.toContain("America/New_York</option>");
  });

  it("retains safe values and renders field errors", () => {
    mocks.useActionState.mockReturnValue([{
      values: { name: "Atlas Local", timezone: "Not/A_Timezone" },
      errors: { timezone: ["Choose a timezone recognized by the database."] },
      message: "Review the Organization setup details.",
    }, vi.fn(), false]);
    const html = renderToStaticMarkup(<OrganizationOnboardingForm />);

    expect(html).toContain('value="Atlas Local"');
    expect(html).toContain('value="Not/A_Timezone"');
    expect(html).toContain("Choose a timezone recognized by the database.");
    expect(html).not.toContain("SQLSTATE");
  });

  it("locks all controls while pending and after terminal success", () => {
    mocks.useActionState.mockReturnValueOnce([{}, vi.fn(), true]);
    const pending = renderToStaticMarkup(<OrganizationOnboardingForm />);
    expect(pending).toContain("Creating...");
    expect(pending.match(/disabled=""/g)).toHaveLength(3);

    mocks.useActionState.mockReturnValueOnce([{ success: true }, vi.fn(), false]);
    const terminal = renderToStaticMarkup(<OrganizationOnboardingForm />);
    expect(terminal).toContain("Organization created");
    expect(terminal.match(/disabled=""/g)).toHaveLength(3);
  });
});
